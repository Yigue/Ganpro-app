BEGIN;
ALTER TABLE public.eventos ADD COLUMN correccion_de text REFERENCES public.eventos(id);
CREATE UNIQUE INDEX event_correction_source ON public.eventos(correccion_de) WHERE correccion_de IS NOT NULL;
CREATE TABLE public.stock_correcciones(
 id text PRIMARY KEY DEFAULT gen_random_uuid()::text,referencia text NOT NULL UNIQUE,
 tipo text NOT NULL CHECK(tipo IN('MUERTE','NACIMIENTO','TRASLADO','PARTO')),animales text[] NOT NULL,
 fecha bigint NOT NULL,fecha_original bigint NOT NULL CHECK(fecha>=fecha_original),kg_ajuste numeric(18,4),valor_ajuste numeric(16,2),
 motivo text NOT NULL CHECK(length(trim(motivo)) BETWEEN 1 AND 2000),actor_id uuid NOT NULL REFERENCES public.perfiles(id),
 registrado_en bigint NOT NULL DEFAULT public.ganpro_next_sync_ms()
);
CREATE INDEX stock_corrections_cut ON public.stock_correcciones(registrado_en);
ALTER TABLE public.stock_correcciones ENABLE ROW LEVEL SECURITY;
CREATE POLICY physical_read ON public.stock_correcciones FOR SELECT TO authenticated USING(public.ganpro_rol() IS NOT NULL);
GRANT SELECT ON public.stock_correcciones TO authenticated;
CREATE TRIGGER ganpro_audit AFTER INSERT ON public.stock_correcciones FOR EACH ROW EXECUTE FUNCTION public.ganpro_audit_row();
CREATE FUNCTION public.ganpro_record_physical_correction(d jsonb,ref text,kind text,ids text[],original_ts bigint,direction_ int) RETURNS text
LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
DECLARE ident text;kg numeric;value_ numeric;ts bigint:=(d->>'fecha')::bigint;
BEGIN
 IF public.ganpro_rol() IS DISTINCT FROM 'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_assert_open(ts);PERFORM public.ganpro_assert_open(original_ts);
 IF ts<original_ts THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
 IF EXISTS(SELECT 1 FROM public.stock_correcciones WHERE referencia=ref) THEN RAISE EXCEPTION 'GANPRO_ALREADY_REVERSED'; END IF;
 IF nullif(trim(d->>'motivo'),'') IS NULL OR length(d->>'motivo')>2000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF kind='TRASLADO' THEN kg=0;value_=0;
 ELSE
  IF d->>'kg_confirmados' IS NOT NULL THEN
   kg=(d->>'kg_confirmados')::numeric;
   IF kg<=0 OR kg>9999*cardinality(ids) OR kg='NaN'::numeric THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
   kg=kg*direction_;
  END IF;
  IF d->>'valor_confirmado' IS NOT NULL THEN
   IF d->>'valor_confirmado'!~'^\d{1,12}(\.\d{1,2})?$' THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
   value_=(d->>'valor_confirmado')::numeric*direction_;
  END IF;
 END IF;
 INSERT INTO public.stock_correcciones(referencia,tipo,animales,fecha,fecha_original,kg_ajuste,valor_ajuste,motivo,actor_id)
 VALUES(ref,kind,ids,ts,original_ts,kg,value_,d->>'motivo',auth.uid()) RETURNING id INTO ident;
 RETURN ident;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_record_physical_correction(jsonb,text,text,text[],bigint,int) FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION public.ganpro_validate_animal() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
DECLARE expected_sex text; BEGIN
 IF nullif(trim(NEW.id_caravana),'') IS NULL OR NEW.sexo NOT IN('M','H') OR NEW.estado NOT IN('ACTIVO','VENDIDO','MUERTO','DESCARTE')
 OR (NEW.peso_actual IS NOT NULL AND (NEW.peso_actual<=0 OR NEW.peso_actual>9999 OR NEW.peso_actual='NaN'::float8)) THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 SELECT sexo INTO expected_sex FROM public.categorias_config WHERE categoria=NEW.categoria;
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 IF expected_sex IS NOT NULL AND expected_sex<>NEW.sexo THEN RAISE EXCEPTION 'GANPRO_SEX_CATEGORY'; END IF;
 IF coalesce(current_setting('ganpro.command',true),'')<>'sync' AND (NEW.lote_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.lotes WHERE id=NEW.lote_id)
 OR NEW.potrero_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.potreros WHERE id=NEW.potrero_id)) THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 IF TG_OP='UPDATE' AND NEW.estado<>OLD.estado AND coalesce(current_setting('ganpro.command',true),'') NOT IN('stock.movement','finance.void','sync','stock.movement-reverse','repro.birth-reverse') THEN
  RAISE EXCEPTION 'GANPRO_INACTIVE_ANIMAL';
 END IF;
 NEW.id_caravana=upper(trim(NEW.id_caravana)); NEW.rfid=nullif(trim(NEW.rfid),'');
 RETURN NEW;
END $$;
CREATE OR REPLACE FUNCTION public.ganpro_inventory_close(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
DECLARE a public.animals; price numeric; animals jsonb:='[]'; supplies jsonb; heads int:=0; kg numeric:=0; val numeric:=0; supplies_value numeric;
 ident text; ts bigint:=public.ganpro_next_sync_ms(); wall_ms bigint:=(extract(epoch FROM clock_timestamp())*1000)::bigint; previous public.inventario_cierres; result jsonb; income numeric; expense numeric; consumption numeric; sold_kg numeric; bought_kg numeric; reversal_income numeric; reversal_expense numeric; missing_kg boolean; reversed_sale_kg numeric; reversed_purchase_kg numeric; reversal_missing boolean; correction_kg numeric;correction_value numeric;correction_missing_kg boolean;correction_missing_value boolean; BEGIN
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
  SELECT coalesce(sum(kg_ajuste),0),coalesce(sum(valor_ajuste),0),coalesce(bool_or(kg_ajuste IS NULL),false),coalesce(bool_or(valor_ajuste IS NULL),false)
  INTO correction_kg,correction_value,correction_missing_kg,correction_missing_value FROM public.stock_correcciones WHERE registrado_en>previous.receipt_tick AND registrado_en<=ts;
  result=jsonb_build_object('correcciones_pendientes',correction_missing_kg OR correction_missing_value,'ajuste_kg',correction_kg,'ajuste_valor',correction_value,'desde',previous.fecha,'ingresos',income,'gastos',expense,'consumos',consumption,'variacion_animales',val-previous.valor_animales,
   'produccion_kg',CASE WHEN missing_kg OR reversal_missing OR correction_missing_kg THEN NULL ELSE sold_kg-bought_kg+kg-previous.kg-correction_kg END,'margen',CASE WHEN correction_missing_value THEN NULL ELSE income-expense-consumption+val-previous.valor_animales-correction_value END);
 END IF;
 INSERT INTO public.inventario_cierres(fecha,receipt_tick,cabezas,kg,valor_animales,valor_insumos,animales,insumos,resultado,actor_id)
 VALUES(wall_ms,ts,heads,kg,val,supplies_value,animals,supplies,result,auth.uid()) RETURNING id INTO ident;
 RETURN jsonb_build_object('id',ident,'message','Inventario físico y valuación conservados; comparación disponible desde el segundo corte');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_validate_animal(),public.ganpro_inventory_close(jsonb) FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION public.ganpro_protect_correction_link() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
BEGIN
 IF ((TG_OP='INSERT' AND NEW.correccion_de IS NOT NULL) OR (TG_OP='UPDATE' AND NEW.correccion_de IS DISTINCT FROM OLD.correccion_de))
 AND coalesce(current_setting('ganpro.command',true),'') NOT IN('stock.movement-reverse','repro.birth-reverse') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER protect_correction_link BEFORE INSERT OR UPDATE ON public.eventos FOR EACH ROW EXECUTE FUNCTION public.ganpro_protect_correction_link();
REVOKE ALL ON FUNCTION public.ganpro_protect_correction_link() FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
