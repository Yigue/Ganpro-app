BEGIN;
CREATE OR REPLACE FUNCTION public.ganpro_guard_managed_document() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
DECLARE cmd text:=coalesce(current_setting('ganpro.command',true),''); BEGIN
 IF TG_OP='INSERT' THEN
  IF NEW.ledger_version=1 AND cmd NOT IN('stock.movement','finance.document','supply.purchase','finance.retention-use','finance.liquidate','finance.offset','finance.offset-reverse') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
  RETURN NEW;
 END IF;
 IF TG_OP='UPDATE' AND OLD.ledger_version=0 AND NEW.ledger_version=1 AND cmd<>'finance.adopt' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF TG_OP='UPDATE' AND OLD.es_inventario AND NEW.anulado_en IS DISTINCT FROM OLD.anulado_en THEN RAISE EXCEPTION 'GANPRO_REVERSAL_REQUIRED'; END IF;
 IF OLD.ledger_version=1 THEN
  IF TG_OP='DELETE' THEN RAISE EXCEPTION 'GANPRO_REVERSAL_REQUIRED'; END IF;
  IF cmd NOT IN('finance.settle','finance.reverse','finance.void','stock.movement','finance.document','supply.purchase','finance.retention-use','finance.liquidate','finance.offset','finance.offset-reverse') AND
   (to_jsonb(NEW)-ARRAY['server_updated_at','updated_at','dte_estado']) IS DISTINCT FROM (to_jsonb(OLD)-ARRAY['server_updated_at','updated_at','dte_estado']) THEN
   RAISE EXCEPTION 'GANPRO_CONFLICT' USING ERRCODE='40001';
  END IF;
  IF NEW.ledger_version<>OLD.ledger_version THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 END IF;
 RETURN coalesce(NEW,OLD);
END $$;
REVOKE ALL ON FUNCTION public.ganpro_guard_managed_document() FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION public.ganpro_inventory_close(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
DECLARE a public.animals; price numeric; animals jsonb:='[]'; supplies jsonb; heads int:=0; kg numeric:=0; val numeric:=0; supplies_value numeric;
 ident text; ts bigint:=public.ganpro_next_sync_ms(); wall_ms bigint:=(extract(epoch FROM clock_timestamp())*1000)::bigint; previous public.inventario_cierres; result jsonb; income numeric; expense numeric; consumption numeric; sold_kg numeric; bought_kg numeric; reversal_income numeric; reversal_expense numeric; missing_kg boolean; reversed_sale_kg numeric; reversed_purchase_kg numeric; reversal_missing boolean; BEGIN
 IF (to_timestamp((d->>'fecha')::bigint/1000.0) AT TIME ZONE 'America/Argentina/Buenos_Aires')::date<>(clock_timestamp() AT TIME ZONE 'America/Argentina/Buenos_Aires')::date THEN RAISE EXCEPTION 'GANPRO_CURRENT_SNAPSHOT'; END IF;
 IF EXISTS(SELECT 1 FROM public.inventario_cierres WHERE (to_timestamp(fecha/1000.0) AT TIME ZONE 'America/Argentina/Buenos_Aires')::date=(clock_timestamp() AT TIME ZONE 'America/Argentina/Buenos_Aires')::date) THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 IF jsonb_typeof(d->'precios')<>'object' THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF EXISTS(SELECT 1 FROM public.suplementos s WHERE stock_kg>0 AND NOT EXISTS(SELECT 1 FROM public.insumos_campo i WHERE i.suplemento_id=s.id)) THEN RAISE EXCEPTION 'GANPRO_UNMANAGED_SUPPLY'; END IF;
 FOR a IN SELECT * FROM public.animals WHERE estado='ACTIVO' LOOP
  price=public.ganpro_money(d->'precios'->>a.categoria);
  IF a.peso_actual IS NULL OR a.peso_actual<=0 THEN RAISE EXCEPTION 'GANPRO_MISSING_WEIGHT'; END IF;
  heads=heads+1;kg=kg+a.peso_actual;val=val+round(price*a.peso_actual::numeric,2);
  animals=animals||jsonb_build_array(jsonb_build_object('id',a.id,'categoria',a.categoria,'peso',a.peso_actual,'precio',price,'valor',round(price*a.peso_actual::numeric,2),'lote_id',a.lote_id,'potrero_id',a.potrero_id));
 END LOOP;
 SELECT coalesce(jsonb_agg(to_jsonb(s)),'[]'),coalesce(sum(valor),0) INTO supplies,supplies_value FROM public.insumos_campo s;
 SELECT * INTO previous FROM public.inventario_cierres ORDER BY fecha DESC LIMIT 1;
 IF FOUND THEN
  -- Receipt timestamps delimit captured operations; saved reports never reprice historical inputs.
  SELECT coalesce(sum(monto) FILTER(WHERE tipo='INGRESO'),0),coalesce(sum(monto) FILTER(WHERE tipo='GASTO' AND NOT es_inventario),0),coalesce(sum(m.kg) FILTER(WHERE categoria='VENTA'),0),coalesce(sum(m.kg) FILTER(WHERE categoria='COMPRA'),0)
  INTO income,expense,sold_kg,bought_kg FROM public.movimientos_financieros m WHERE NOT m.es_capital AND m.server_created_at>previous.receipt_tick AND m.server_created_at<=ts AND anulado_en IS NULL;
  SELECT coalesce(sum(-(next->>'monto')::numeric) FILTER(WHERE next->>'tipo'='INGRESO'),0),coalesce(sum(-(next->>'monto')::numeric) FILTER(WHERE next->>'tipo'='GASTO' AND NOT (next->>'es_inventario')::boolean),0)
  INTO reversal_income,reversal_expense FROM public.command_audit JOIN public.movimientos_financieros original_doc ON original_doc.id=command_audit.record_id WHERE NOT original_doc.es_capital AND table_name='movimientos_financieros' AND command_audit.previous->>'anulado_en' IS NULL AND next->>'anulado_en' IS NOT NULL AND command_audit.recorded_tick>previous.receipt_tick AND command_audit.recorded_tick<=ts AND original_doc.server_created_at<=previous.receipt_tick;
  SELECT coalesce(sum(m.kg) FILTER(WHERE m.categoria='VENTA'),0),
   coalesce(sum(m.kg) FILTER(WHERE m.categoria='COMPRA'),0),coalesce(bool_or(m.kg IS NULL),false)
  INTO reversed_sale_kg,reversed_purchase_kg,reversal_missing
  FROM public.movimientos_financieros m WHERE m.anulado_en IS NOT NULL
   AND m.server_created_at<=previous.receipt_tick AND m.categoria IN('VENTA','COMPRA')
   AND EXISTS(SELECT 1 FROM public.command_audit audit WHERE audit.table_name='movimientos_financieros'
    AND audit.record_id=m.id AND audit.previous->>'anulado_en' IS NULL
    AND audit.next->>'anulado_en' IS NOT NULL AND audit.recorded_tick>previous.receipt_tick
    AND audit.recorded_tick<=ts);
  sold_kg=sold_kg-reversed_sale_kg;bought_kg=bought_kg-reversed_purchase_kg;
  income=income+reversal_income;expense=expense+reversal_expense;
  SELECT EXISTS(SELECT 1 FROM public.movimientos_financieros m WHERE NOT m.es_capital AND m.server_created_at>previous.receipt_tick AND m.server_created_at<=ts AND m.categoria IN('COMPRA','VENTA') AND m.kg IS NULL AND m.anulado_en IS NULL) INTO missing_kg;
  SELECT -coalesce(sum(valor),0) INTO consumption FROM public.insumo_movimientos WHERE origen='CONSUMO' AND registrado_en>previous.receipt_tick AND registrado_en<=ts;
  result=jsonb_build_object('desde',previous.fecha,'ingresos',income,'gastos',expense,'consumos',consumption,'variacion_animales',val-previous.valor_animales,
   'produccion_kg',CASE WHEN missing_kg OR reversal_missing THEN NULL ELSE sold_kg-bought_kg+kg-previous.kg END,'margen',income-expense-consumption+val-previous.valor_animales);
 END IF;
 INSERT INTO public.inventario_cierres(fecha,receipt_tick,cabezas,kg,valor_animales,valor_insumos,animales,insumos,resultado,actor_id)
 VALUES(wall_ms,ts,heads,kg,val,supplies_value,animals,supplies,result,auth.uid()) RETURNING id INTO ident;
 RETURN jsonb_build_object('id',ident,'message','Inventario físico y valuación conservados; comparación disponible desde el segundo corte');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_inventory_close(jsonb) FROM PUBLIC,anon,authenticated,service_role;
ALTER FUNCTION public.ganpro_finance_void(jsonb) RENAME TO ganpro_finance_void_v83;
CREATE FUNCTION public.ganpro_finance_void(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
BEGIN
 IF EXISTS(SELECT 1 FROM public.activos_empresa WHERE movimiento_id=d->>'id' AND anulado_en IS NULL)
 OR EXISTS(SELECT 1 FROM public.activo_eventos WHERE movimiento_id=d->>'id' AND anulado_en IS NULL)
 THEN RAISE EXCEPTION 'GANPRO_ASSET_CORRECTION'; END IF;
 RETURN public.ganpro_finance_void_v83(d);
END $$;
REVOKE ALL ON FUNCTION public.ganpro_finance_void_v83(jsonb),public.ganpro_finance_void(jsonb) FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION public.ganpro_protect_domain_fields() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,extensions AS $$
BEGIN
 IF TG_TABLE_NAME='animals' THEN
 IF TG_OP='UPDATE' AND (NEW.madre_id IS DISTINCT FROM OLD.madre_id OR NEW.padre_id IS DISTINCT FROM OLD.padre_id)
 AND coalesce(current_setting('ganpro.command',true),'') NOT IN('repro.stage','repro.birth','repro.parentage') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 END IF;
 IF TG_TABLE_NAME='movimientos_financieros' THEN
 IF NEW.es_capital AND (TG_OP='INSERT' OR NEW.es_capital IS DISTINCT FROM OLD.es_capital) AND coalesce(current_setting('ganpro.command',true),'')<>'finance.document' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF TG_OP='UPDATE' AND NEW.es_inventario IS DISTINCT FROM OLD.es_inventario
 AND coalesce(current_setting('ganpro.command',true),'')<>'supply.purchase' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 END IF;
 RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_protect_domain_fields() FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION public.ganpro_animals_at(ts bigint) RETURNS TABLE(id text,lote_id text,potrero_id text)
LANGUAGE sql STABLE SET search_path=pg_catalog,public,extensions AS $$
 SELECT a.id,
 CASE WHEN past.id IS NOT NULL THEN past.lote_destino_id WHEN future.id IS NOT NULL THEN future.lote_origen_id ELSE a.lote_id END,
 CASE WHEN past.id IS NOT NULL THEN past.potrero_destino_id WHEN future.id IS NOT NULL THEN future.potrero_origen_id ELSE a.potrero_id END
 FROM public.animals a
 LEFT JOIN LATERAL(SELECT * FROM public.animal_movements m WHERE m.animal_id=a.id AND fecha<=ts ORDER BY fecha DESC,created_at DESC LIMIT 1) past ON true
 LEFT JOIN LATERAL(SELECT * FROM public.animal_movements m WHERE m.animal_id=a.id AND fecha>ts ORDER BY fecha,created_at LIMIT 1) future ON true
 LEFT JOIN LATERAL(SELECT tipo,valor FROM public.eventos e WHERE e.animal_id=a.id AND timestamp<=ts AND tipo IN('COMPRA','NACIMIENTO','ALTA_INICIAL','VENTA','MUERTE','ANULACION') ORDER BY timestamp DESC,created_at DESC LIMIT 1) life ON true
 WHERE coalesce((SELECT min(timestamp) FROM public.eventos WHERE animal_id=a.id AND tipo IN('COMPRA','NACIMIENTO','ALTA_INICIAL')),a.created_at)<=ts
 AND CASE WHEN life.tipo IN('VENTA','MUERTE') THEN false WHEN life.tipo='ANULACION' THEN life.valor>0
 WHEN life.tipo IN('COMPRA','NACIMIENTO','ALTA_INICIAL') THEN true ELSE a.estado='ACTIVO' OR a.updated_at>ts END
$$;
REVOKE ALL ON FUNCTION public.ganpro_animals_at(bigint) FROM PUBLIC,anon,authenticated,service_role;
CREATE INDEX ganpro_entry_history ON public.eventos(animal_id,tipo,timestamp);
CREATE INDEX ganpro_pending_weights ON public.eventos(id) WHERE tipo IN('PESO_ORIGEN_PENDIENTE','PESAJE_INCOMPLETO');
CREATE INDEX ganpro_pending_health ON public.operation_logs(id) WHERE NOT receptores_fijados;
CREATE INDEX ganpro_legacy_finance ON public.movimientos_financieros(id) WHERE ledger_version=0;
COMMIT;
