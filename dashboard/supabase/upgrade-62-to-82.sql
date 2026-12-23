-- GANPRO: base 01–62 completas. Ejecutar TODO junto.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='180s';
SELECT pg_advisory_xact_lock(20261109,1);
DO $preflight$ BEGIN
 IF to_regprocedure('public.ganpro_analysis_capabilities()') IS NULL OR
 to_regprocedure('public.ganpro_treasury_snapshot(bigint)') IS NULL OR
 to_regprocedure('public.ganpro_paddock_save(jsonb)') IS NULL THEN
 RAISE EXCEPTION 'Se requieren las migraciones 01–62 completas. No se modificó nada.'; END IF;
 IF to_regclass('public.dispositivos_campo') IS NOT NULL OR
 EXISTS(SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='eventos' AND column_name='origen_peso') THEN
 RAISE EXCEPTION 'Hay cambios 63+. Revisar el estado antes de continuar. No se modificó nada.'; END IF;
END $preflight$;

-- 20261124000063_measurement_provenance.sql / SHA256 8cf60c9b29d8a5b4fd25d47f72569aa44bb3f8579dca5af0068ad85d98409fe7
ALTER TABLE public.eventos ADD COLUMN origen_peso text NOT NULL DEFAULT 'LEGADO'
 CHECK(origen_peso IN('LEGADO','INDIVIDUAL','COLECTIVO','ESTIMADO'));
-- Invalid legacy readings retain their value, date and identity for review.
UPDATE public.eventos SET tipo='PESAJE_INCOMPLETO'
 WHERE tipo='PESAJE' AND (valor IS NULL OR valor<=0 OR valor>9999 OR valor='NaN'::float8);
-- The original amount and timestamp remain available. Purchase averages are estimates.
UPDATE public.eventos e SET tipo='PESO_ESTIMADO',origen_peso='COLECTIVO'
WHERE e.tipo='PESAJE' AND EXISTS(
 SELECT 1 FROM public.eventos entry WHERE entry.animal_id=e.animal_id
 AND entry.tipo='COMPRA' AND entry.timestamp=e.timestamp)
AND EXISTS(SELECT 1 FROM public.movimientos_financieros d WHERE e.animal_id=ANY(d.animal_ids)
 AND d.categoria='COMPRA' AND d.fecha=e.timestamp AND d.kg IS NOT NULL AND d.cabezas>0
 AND abs(e.valor-d.kg/d.cabezas)<0.0001);
-- A weight is a measurement only when the recorded operation provides that provenance.
UPDATE public.eventos e SET tipo='PESO_ESTIMADO',origen_peso='ESTIMADO'
 WHERE e.tipo='PESAJE' AND EXISTS(SELECT 1 FROM public.command_audit a
 WHERE a.table_name='eventos' AND a.record_id=e.id AND a.source='stock.generic');
UPDATE public.eventos e SET origen_peso='INDIVIDUAL'
 WHERE e.tipo='PESAJE' AND EXISTS(SELECT 1 FROM public.command_audit a
 WHERE a.table_name='eventos' AND a.record_id=e.id AND a.source IN('stock.save','stock.readings','stock.import','sync'));
UPDATE public.eventos SET tipo='PESO_ORIGEN_PENDIENTE' WHERE tipo='PESAJE' AND origen_peso='LEGADO';
CREATE FUNCTION public.ganpro_weight_origin() RETURNS trigger
LANGUAGE plpgsql SET search_path=public AS $$
BEGIN
 IF NEW.tipo='PESAJE' THEN
  IF NEW.valor IS NULL OR NEW.valor<=0 OR NEW.valor>9999 OR NEW.valor='NaN'::float8 THEN
   RAISE EXCEPTION 'GANPRO_INVALID_INPUT';
  END IF;
  IF current_setting('ganpro.command',true) IN('stock.movement','stock.generic') THEN
   NEW.tipo='PESO_ESTIMADO';NEW.origen_peso=CASE WHEN current_setting('ganpro.command',true)='stock.generic' THEN 'ESTIMADO' ELSE 'COLECTIVO' END;
  ELSE NEW.origen_peso='INDIVIDUAL'; END IF;
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER weight_origin BEFORE INSERT ON public.eventos
 FOR EACH ROW EXECUTE FUNCTION public.ganpro_weight_origin();

ALTER TABLE public.potrero_feeding_logs ADD COLUMN kg_materia_seca numeric(18,4);
CREATE FUNCTION public.ganpro_feeding_dry_matter() RETURNS trigger
LANGUAGE plpgsql SET search_path=public AS $$
DECLARE fraction numeric; BEGIN
 IF current_setting('ganpro.command',true)='nutrition.deliver' THEN
  SELECT sum((x->>'porcentaje')::numeric*s.materia_seca_pct/10000)
  INTO fraction FROM jsonb_array_elements(NEW.snapshot_formula) x
  JOIN public.suplementos s ON s.id=x->>'suplemento_id';
  IF fraction IS NULL OR fraction<=0 OR fraction>1 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
  NEW.kg_materia_seca=round(NEW.cantidad_kg::numeric*fraction,4);
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER feeding_dry_matter BEFORE INSERT ON public.potrero_feeding_logs
 FOR EACH ROW EXECUTE FUNCTION public.ganpro_feeding_dry_matter();
REVOKE ALL ON FUNCTION public.ganpro_weight_origin(),public.ganpro_feeding_dry_matter() FROM PUBLIC;

-- 20261124000064_reversal_production.sql / SHA256 8a69eeb21761114e3873712c97e73a0bcdecbe728be15de1a8651866ec89e176
CREATE OR REPLACE FUNCTION public.ganpro_inventory_close(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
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
  INTO income,expense,sold_kg,bought_kg FROM public.movimientos_financieros m WHERE m.server_created_at>previous.receipt_tick AND m.server_created_at<=ts AND anulado_en IS NULL;
  SELECT coalesce(sum(-(next->>'monto')::numeric) FILTER(WHERE next->>'tipo'='INGRESO'),0),coalesce(sum(-(next->>'monto')::numeric) FILTER(WHERE next->>'tipo'='GASTO' AND NOT (next->>'es_inventario')::boolean),0)
  INTO reversal_income,reversal_expense FROM public.command_audit JOIN public.movimientos_financieros original_doc ON original_doc.id=command_audit.record_id WHERE table_name='movimientos_financieros' AND command_audit.previous->>'anulado_en' IS NULL AND next->>'anulado_en' IS NOT NULL AND command_audit.recorded_tick>previous.receipt_tick AND command_audit.recorded_tick<=ts AND original_doc.server_created_at<=previous.receipt_tick;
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
  SELECT EXISTS(SELECT 1 FROM public.movimientos_financieros m WHERE m.server_created_at>previous.receipt_tick AND m.server_created_at<=ts AND m.categoria IN('COMPRA','VENTA') AND m.kg IS NULL AND m.anulado_en IS NULL) INTO missing_kg;
  SELECT -coalesce(sum(valor),0) INTO consumption FROM public.insumo_movimientos WHERE origen='CONSUMO' AND registrado_en>previous.receipt_tick AND registrado_en<=ts;
  result=jsonb_build_object('desde',previous.fecha,'ingresos',income,'gastos',expense,'consumos',consumption,'variacion_animales',val-previous.valor_animales,
   'produccion_kg',CASE WHEN missing_kg OR reversal_missing THEN NULL ELSE sold_kg-bought_kg+kg-previous.kg END,'margen',income-expense-consumption+val-previous.valor_animales);
 END IF;
 INSERT INTO public.inventario_cierres(fecha,receipt_tick,cabezas,kg,valor_animales,valor_insumos,animales,insumos,resultado,actor_id)
 VALUES(wall_ms,ts,heads,kg,val,supplies_value,animals,supplies,result,auth.uid()) RETURNING id INTO ident;
 RETURN jsonb_build_object('id',ident,'message','Inventario físico y valuación conservados; comparación disponible desde el segundo corte');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_inventory_close(jsonb) FROM PUBLIC;

-- 20261124000065_profile_admission.sql / SHA256 92982676e29b1d62112f4c802d595b61b3ed127672c11b1c64829c98798dfcb8
ALTER TABLE public.perfiles ADD COLUMN aprobado boolean NOT NULL DEFAULT true;
ALTER TABLE public.perfiles ALTER COLUMN aprobado SET DEFAULT false;
CREATE OR REPLACE FUNCTION public.ganpro_rol() RETURNS text
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=public AS $$
 SELECT rol FROM public.perfiles WHERE id=auth.uid() AND aprobado
$$;
CREATE OR REPLACE FUNCTION public.ganpro_crear_perfil() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
BEGIN
 PERFORM public.ganpro_lock();
 INSERT INTO public.perfiles(id,email,nombre,rol,aprobado)
 VALUES(NEW.id,NEW.email,coalesce(NEW.raw_user_meta_data->>'nombre',split_part(NEW.email,'@',1)),'asesor',false);
 RETURN NEW;
END $$;
CREATE OR REPLACE FUNCTION public.ganpro_last_admin() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
BEGIN
 IF OLD.rol='admin' AND OLD.aprobado AND
 (TG_OP='DELETE' OR NEW.rol<>'admin' OR NOT NEW.aprobado) AND
 (SELECT count(*) FROM public.perfiles WHERE rol='admin' AND aprobado)<=1
 THEN RAISE EXCEPTION 'GANPRO_LAST_ADMIN'; END IF;
 RETURN coalesce(NEW,OLD);
END $$;
REVOKE ALL ON FUNCTION public.ganpro_crear_perfil(),public.ganpro_last_admin() FROM PUBLIC;

-- 20261124000066_device_sync.sql / SHA256 3a648170ac021b08247641a27ebe741cedd1f0edf50e0200d0b46deb1b3d3aba
CREATE TABLE public.dispositivos_campo(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),usuario_id uuid NOT NULL REFERENCES public.perfiles(id),
 nombre text NOT NULL CHECK(length(nombre) BETWEEN 1 AND 120),token_hash text NOT NULL UNIQUE,
 revocado_en bigint,created_at bigint NOT NULL DEFAULT public.ganpro_now_ms()
);
ALTER TABLE public.dispositivos_campo ENABLE ROW LEVEL SECURITY;
CREATE POLICY device_admin ON public.dispositivos_campo FOR SELECT TO authenticated
 USING(public.ganpro_rol()='admin');
CREATE FUNCTION public.ganpro_device_register(p_user uuid,p_name text,p_key uuid DEFAULT gen_random_uuid()) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE token text:=encode(gen_random_bytes(32),'hex'); device uuid; receipt public.command_receipts; result jsonb;
 fingerprint text:=encode(sha256(convert_to(jsonb_build_object('user',p_user,'name',p_name)::text,'UTF8')),'hex'); BEGIN
 IF public.ganpro_rol()<>'admin' OR public.ganpro_rol() IS NULL THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_lock();
 SELECT * INTO receipt FROM public.command_receipts WHERE id=p_key;
 IF FOUND THEN
  IF receipt.actor_id<>auth.uid() OR receipt.command<>'config.device-register' OR receipt.fingerprint<>fingerprint THEN RAISE EXCEPTION 'GANPRO_IDEMPOTENCY_CONFLICT'; END IF;
  RETURN receipt.result;
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.perfiles WHERE id=p_user AND aprobado AND rol IN('admin','campo')) THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 INSERT INTO public.dispositivos_campo(usuario_id,nombre,token_hash)
 VALUES(p_user,trim(p_name),encode(sha256(convert_to(token,'UTF8')),'hex')) RETURNING id INTO device;
 result=jsonb_build_object('id',device,'token',token);
 INSERT INTO public.command_receipts(id,actor_id,command,fingerprint,result) VALUES(p_key,auth.uid(),'config.device-register',fingerprint,result);
 RETURN result;
END $$;
CREATE FUNCTION public.ganpro_device_revoke(p_id uuid) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
BEGIN
 IF public.ganpro_rol()<>'admin' OR public.ganpro_rol() IS NULL THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 UPDATE public.dispositivos_campo SET revocado_en=public.ganpro_now_ms() WHERE id=p_id;
END $$;
CREATE FUNCTION public.ganpro_device_exchange(p_hash text,p_action text,p_since bigint DEFAULT 0,p_changes jsonb DEFAULT '{}') RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE device public.dispositivos_campo; result jsonb; operator_role text; BEGIN
 PERFORM public.ganpro_lock();
 SELECT d.* INTO device FROM public.dispositivos_campo d JOIN public.perfiles p ON p.id=d.usuario_id
 WHERE d.token_hash=p_hash AND d.revocado_en IS NULL AND p.aprobado AND p.rol IN('admin','campo');
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_UNAUTHORIZED'; END IF;
 PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',device.usuario_id,'role','authenticated')::text,true);
 PERFORM set_config('ganpro.device',device.id::text,true);
 operator_role=public.ganpro_rol();
 IF p_action='ping' THEN RETURN jsonb_build_object('ok',true,'timestamp',public.ganpro_now_ms()); END IF;
 IF p_action='command' THEN
  IF p_changes->>'device_id' IS DISTINCT FROM device.id::text THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
  IF p_changes->>'name' NOT IN('finance.document','health.apply','health.apply-many','stock.movement','stock.generic','stock.readings','stock.save','repro.stage')
  THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
  RETURN public.ganpro_command(p_changes->>'name',(p_changes->>'key')::uuid,p_changes->'data');
 END IF;
 IF p_action='push' THEN
  PERFORM public.ganpro_sync_push(p_changes,p_since);
  RETURN jsonb_build_object('ok',true);
 END IF;
 IF p_action='pull' THEN
  result=public.ganpro_sync_pull(p_since);
  RETURN result||jsonb_build_object('ganpro',jsonb_build_object(
   'role',operator_role,'deviceId',device.id,'asOf',public.ganpro_now_ms(),
   'withdrawals',(SELECT coalesce(jsonb_agg(jsonb_build_object('animalId',a.id,'until',l.until)),'[]')
    FROM public.animals a JOIN LATERAL(
     SELECT max(fecha_fin_carencia) until FROM public.operation_logs log
     WHERE log.fecha_fin_carencia>public.ganpro_now_ms() AND log.fecha_aplicacion<=public.ganpro_now_ms()
     AND (log.animal_id=a.id OR EXISTS(SELECT 1 FROM public.aplicacion_animales r WHERE r.aplicacion_id=log.id AND r.animal_id=a.id))
    ) l ON l.until IS NOT NULL),
   'healthSupplies',(SELECT coalesce(jsonb_agg(jsonb_build_object('id',id,'operationId',operation_id,'unit',unidad)),'[]') FROM public.insumos_campo WHERE tipo='MEDICAMENTO'),
   'batches',(SELECT coalesce(jsonb_agg(jsonb_build_object('id',id,'supplyId',insumo_id,'name',nombre,'quantity',cantidad::float8,'expiresAt',caducidad)),'[]') FROM public.insumo_partidas WHERE cantidad>0),
   'treasury',CASE WHEN operator_role='admin' THEN public.ganpro_treasury_snapshot() ELSE NULL END));
 END IF;
 RAISE EXCEPTION 'GANPRO_INVALID_INPUT';
END $$;
REVOKE ALL ON FUNCTION public.ganpro_device_register(uuid,text,uuid),public.ganpro_device_revoke(uuid),public.ganpro_device_exchange(text,text,bigint,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ganpro_device_register(uuid,text,uuid),public.ganpro_device_revoke(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.ganpro_device_exchange(text,text,bigint,jsonb) TO service_role;
CREATE OR REPLACE FUNCTION public.ganpro_command(p_name text,p_key uuid,p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE cached public.command_receipts; result jsonb; fingerprint text; BEGIN
 IF public.ganpro_rol()<>'admin' AND p_data->>'pagado' IS NOT NULL
 AND coalesce((p_data->>'pagado')::numeric,0)<>0 THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_lock();
 IF auth.uid() IS NULL OR coalesce(public.ganpro_rol(),'') NOT IN('admin','campo') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF (p_name LIKE 'bank.%' OR p_name IN('inventory.close','config.categories','finance.account','finance.settle','finance.transfer','finance.reverse','finance.void','finance.close','finance.adopt')) AND public.ganpro_rol()<>'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF p_key IS NULL OR p_data IS NULL OR octet_length(p_data::text)>4000000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 fingerprint=encode(sha256(convert_to(p_name||':'||p_data::text,'UTF8')),'hex');
 SELECT * INTO cached FROM public.command_receipts WHERE id=p_key;
 IF FOUND THEN
  IF cached.actor_id<>auth.uid() OR cached.command<>p_name OR cached.fingerprint<>fingerprint THEN RAISE EXCEPTION 'GANPRO_IDEMPOTENCY_CONFLICT'; END IF;
  RETURN cached.result;
 END IF;
 PERFORM set_config('ganpro.command',p_name,true);PERFORM set_config('ganpro.command_key',p_key::text,true);
 CASE p_name
 WHEN 'config.paddock' THEN result=public.ganpro_paddock_save(p_data);
 WHEN 'repro.service' THEN result=public.ganpro_service_create(p_data);
 WHEN 'stock.lot-save' THEN result=public.ganpro_lot_save(p_data);
 WHEN 'health.schedule-status' THEN result=public.ganpro_schedule_status(p_data);
 WHEN 'stock.generic' THEN result=public.ganpro_stock_generic(p_data);
 WHEN 'stock.readings' THEN result=public.ganpro_stock_readings(p_data);
 WHEN 'config.categories' THEN result=public.ganpro_config_categories(p_data);
 WHEN 'scenario.close' THEN result=public.ganpro_scenario_close(p_data);
 WHEN 'supply.open' THEN result=public.ganpro_supply_open(p_data);
 WHEN 'supply.purchase' THEN result=public.ganpro_supply_purchase(p_data);
 WHEN 'supply.consume' THEN result=public.ganpro_supply_consume(p_data);
 WHEN 'nutrition.formula' THEN result=public.ganpro_nutrition_formula(p_data);
 WHEN 'nutrition.deliver' THEN result=public.ganpro_nutrition_deliver(p_data);
 WHEN 'repro.cycle' THEN result=public.ganpro_repro_cycle(p_data);
 WHEN 'repro.stage' THEN result=public.ganpro_repro_stage(p_data);
 WHEN 'grazing.plan' THEN result=public.ganpro_grazing_plan(p_data);
 WHEN 'grazing.start' THEN result=public.ganpro_grazing_stage(p_data,false);
 WHEN 'grazing.finish' THEN result=public.ganpro_grazing_stage(p_data,true);
 WHEN 'inventory.close' THEN result=public.ganpro_inventory_close(p_data);
 WHEN 'bank.import' THEN result=public.ganpro_bank_import(p_data);
 WHEN 'bank.match' THEN result=public.ganpro_bank_match(p_data);
 WHEN 'scenario.save' THEN result=public.ganpro_scenario_save(p_data);
 WHEN 'document.attach' THEN result=public.ganpro_document_attach(p_data);

 WHEN 'stock.save' THEN result=public.ganpro_stock_save(p_data);
 WHEN 'stock.recat' THEN result=public.ganpro_stock_recat(p_data);
 WHEN 'stock.import' THEN result=public.ganpro_stock_import(p_data);
 WHEN 'stock.movement' THEN result=public.ganpro_stock_movement(p_data);
 WHEN 'finance.adopt' THEN result=public.ganpro_finance_adopt(p_data);
 WHEN 'finance.document' THEN result=public.ganpro_finance_document(p_data);
 WHEN 'finance.settle' THEN result=public.ganpro_finance_settle(p_data);
 WHEN 'finance.account' THEN result=public.ganpro_cash_account(p_data);
 WHEN 'finance.transfer' THEN result=public.ganpro_cash_transfer(p_data);
 WHEN 'finance.reverse' THEN result=public.ganpro_cash_reverse(p_data);
 WHEN 'finance.close' THEN result=public.ganpro_cash_close(p_data);
 WHEN 'finance.void' THEN result=public.ganpro_finance_void(p_data);
 WHEN 'map.save' THEN result=public.ganpro_map_save(p_data);
 WHEN 'health.apply' THEN result=public.ganpro_health_apply(p_data);
 WHEN 'batch' THEN result=public.ganpro_apply_batch(p_data);
 ELSE RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END CASE;
 INSERT INTO public.command_receipts(id,actor_id,command,fingerprint,result) VALUES(p_key,auth.uid(),p_name,fingerprint,result);
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_command(text,uuid,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ganpro_command(text,uuid,jsonb) TO authenticated;


-- 20261124000067_company_funding.sql / SHA256 5c683c2e01ee032d2d236a6c84ed30aeac2b52653c0a900a42f646e8410f860a
ALTER TABLE public.asientos_caja ADD COLUMN naturaleza text NOT NULL DEFAULT 'OPERATIVO'
 CHECK(naturaleza IN('OPERATIVO','APORTE','RETIRO','PRESTAMO','CAPITAL'));
CREATE TABLE public.financiamientos(
 id text PRIMARY KEY DEFAULT gen_random_uuid()::text,acreedor text NOT NULL,
 principal numeric(16,2) NOT NULL CHECK(principal>0),saldo numeric(16,2) NOT NULL CHECK(saldo>=0),
 fecha bigint NOT NULL,vencimiento bigint NOT NULL CHECK(vencimiento>=fecha)
);
CREATE TABLE public.movimientos_capital(
 id text PRIMARY KEY DEFAULT gen_random_uuid()::text,financiamiento_id text REFERENCES public.financiamientos(id),
 asiento_id text NOT NULL UNIQUE REFERENCES public.asientos_caja(id),tipo text NOT NULL,
 capital numeric(16,2) NOT NULL,interes numeric(16,2) NOT NULL DEFAULT 0
);
CREATE FUNCTION public.ganpro_company_funding(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=public AS $$
DECLARE kind text:=d->>'tipo'; amount numeric:=public.ganpro_money(d->>'monto');
 interest numeric:=coalesce((d->>'interes')::numeric,0); ts bigint:=(d->>'fecha')::bigint;
 loan public.financiamientos; entry_id text; loan_id text; result jsonb;
BEGIN
 IF public.ganpro_rol()<>'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_assert_open(ts);
 IF NOT EXISTS(SELECT 1 FROM public.cuentas_caja WHERE id=d->>'cuenta_id' AND fecha_apertura<=ts)
 OR nullif(trim(d->>'motivo'),'') IS NULL OR (kind<>'CAPITAL' AND interest<>0) OR interest<0 OR interest='NaN'::numeric
 THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 IF kind='PRESTAMO' THEN
  IF nullif(trim(d->>'acreedor'),'') IS NULL OR (d->>'vencimiento')::bigint<ts THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
  INSERT INTO public.financiamientos(acreedor,principal,saldo,fecha,vencimiento)
  VALUES(d->>'acreedor',amount,amount,ts,(d->>'vencimiento')::bigint) RETURNING id INTO loan_id;
 ELSIF kind='CAPITAL' THEN
  SELECT * INTO loan FROM public.financiamientos WHERE id=d->>'financiamiento_id';
  IF NOT FOUND OR amount>loan.saldo OR ts<loan.fecha THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
  loan_id=loan.id;
  UPDATE public.financiamientos SET saldo=saldo-amount WHERE id=loan.id;
 ELSIF kind NOT IN('APORTE','RETIRO') OR interest<>0 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT';
 END IF;
 INSERT INTO public.asientos_caja(cuenta_id,monto,fecha,motivo,actor_id,naturaleza)
 VALUES(d->>'cuenta_id',CASE WHEN kind IN('CAPITAL','RETIRO') THEN -amount ELSE amount END,
 ts,d->>'motivo',auth.uid(),kind) RETURNING id INTO entry_id;
 INSERT INTO public.movimientos_capital(financiamiento_id,asiento_id,tipo,capital,interes)
 VALUES(loan_id,entry_id,kind,amount,interest);
 IF interest>0 THEN
  PERFORM set_config('ganpro.command','finance.document',true);
  result=public.ganpro_finance_document(jsonb_build_object('tipo','GASTO','categoria','INTERESES',
   'monto',interest::text,'fecha',ts,'vencimiento',ts,'contraparte',loan.acreedor,
   'descripcion','Intereses de financiamiento '||loan_id,'pagado',interest::text,'cuenta_id',d->>'cuenta_id'));
  PERFORM set_config('ganpro.command','company.funding',true);
 END IF;
 RETURN jsonb_build_object('id',entry_id,'message','Movimiento de capital y caja registrados','financiamiento_id',loan_id);
END $$;
REVOKE ALL ON FUNCTION public.ganpro_company_funding(jsonb) FROM PUBLIC;
DO $$ DECLARE t text; BEGIN
 FOREACH t IN ARRAY ARRAY['financiamientos','movimientos_capital'] LOOP
  EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY',t);
  EXECUTE format('CREATE POLICY company_read ON public.%I FOR SELECT TO authenticated USING(public.ganpro_rol() IS NOT NULL)',t);
  EXECUTE format('CREATE TRIGGER ganpro_audit AFTER INSERT OR UPDATE OR DELETE ON public.%I FOR EACH ROW EXECUTE FUNCTION public.ganpro_audit_row()',t);
 END LOOP;
END $$;

-- 20261124000068_counterparties.sql / SHA256 415f56862301d10a004b87ff23a5b00ee6886e4e244e784ac5c57f07f572fb90
CREATE TABLE public.terceros(
 id text PRIMARY KEY DEFAULT gen_random_uuid()::text,nombre text NOT NULL CHECK(length(trim(nombre)) BETWEEN 1 AND 200),
 documento text,contacto text,notas text,server_updated_at bigint NOT NULL DEFAULT public.ganpro_next_sync_ms()
);
CREATE UNIQUE INDEX terceros_name ON public.terceros(lower(trim(nombre)));
ALTER TABLE public.terceros ENABLE ROW LEVEL SECURITY;
CREATE POLICY thirdparty_read ON public.terceros FOR SELECT TO authenticated USING(public.ganpro_rol() IS NOT NULL);
ALTER TABLE public.movimientos_financieros ADD COLUMN tercero_id text REFERENCES public.terceros(id);
CREATE FUNCTION public.ganpro_counterparty_save(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=public AS $$
DECLARE ident text:=coalesce(d->>'id',gen_random_uuid()::text); old public.terceros; BEGIN
 IF length(d->>'nombre')>200 OR length(d->>'contacto')>300 OR length(d->>'notas')>2000
 OR nullif(trim(d->>'nombre'),'') IS NULL THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF EXISTS(SELECT 1 FROM public.terceros WHERE lower(trim(nombre))=lower(trim(d->>'nombre')) AND id<>ident) THEN RAISE EXCEPTION 'GANPRO_DUPLICATE_PARTY'; END IF;
 SELECT * INTO old FROM public.terceros WHERE id=ident;
 IF NOT FOUND AND d ? 'id' THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 IF FOUND AND old.server_updated_at IS DISTINCT FROM (d->>'expected_version')::bigint THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 INSERT INTO public.terceros(id,nombre,documento,contacto,notas) VALUES(ident,trim(d->>'nombre'),d->>'documento',d->>'contacto',d->>'notas')
 ON CONFLICT(id) DO UPDATE SET nombre=EXCLUDED.nombre,documento=EXCLUDED.documento,contacto=EXCLUDED.contacto,notas=EXCLUDED.notas,server_updated_at=public.ganpro_next_sync_ms();
 RETURN jsonb_build_object('id',ident,'message','Cliente / proveedor guardado');
END $$;
ALTER FUNCTION public.ganpro_finance_document(jsonb) RENAME TO ganpro_finance_document_v66;
CREATE FUNCTION public.ganpro_finance_document(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=public AS $$
DECLARE party public.terceros; result jsonb; BEGIN
 IF nullif(d->>'tercero_id','') IS NOT NULL THEN
  SELECT * INTO party FROM public.terceros WHERE id=d->>'tercero_id';
  IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
  d=d||jsonb_build_object('contraparte',party.nombre);
 END IF;
 result=public.ganpro_finance_document_v66(d);
 IF party.id IS NOT NULL THEN UPDATE public.movimientos_financieros SET tercero_id=party.id WHERE id=result->>'id'; END IF;
 RETURN result;
END $$;
CREATE TRIGGER ganpro_audit AFTER INSERT OR UPDATE OR DELETE ON public.terceros FOR EACH ROW EXECUTE FUNCTION public.ganpro_audit_row();
REVOKE ALL ON FUNCTION public.ganpro_counterparty_save(jsonb),public.ganpro_finance_document_v66(jsonb),public.ganpro_finance_document(jsonb) FROM PUBLIC;

-- 20261124000069_business_dispatcher.sql / SHA256 586c16c33e3e4a703026d0ff17eadd2dd75076cde350c9950e7b495c06370822
CREATE OR REPLACE FUNCTION public.ganpro_command(p_name text,p_key uuid,p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE cached public.command_receipts; result jsonb; fingerprint text; BEGIN
 IF public.ganpro_rol()<>'admin' AND p_data->>'pagado' IS NOT NULL
 AND coalesce((p_data->>'pagado')::numeric,0)<>0 THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_lock();
 IF auth.uid() IS NULL OR coalesce(public.ganpro_rol(),'') NOT IN('admin','campo') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF (p_name LIKE 'bank.%' OR p_name IN('inventory.close','config.categories','company.funding','finance.account','finance.settle','finance.transfer','finance.reverse','finance.void','finance.close','finance.adopt')) AND public.ganpro_rol()<>'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF p_key IS NULL OR p_data IS NULL OR octet_length(p_data::text)>4000000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 fingerprint=encode(sha256(convert_to(p_name||':'||p_data::text,'UTF8')),'hex');
 SELECT * INTO cached FROM public.command_receipts WHERE id=p_key;
 IF FOUND THEN
  IF cached.actor_id<>auth.uid() OR cached.command<>p_name OR cached.fingerprint<>fingerprint THEN RAISE EXCEPTION 'GANPRO_IDEMPOTENCY_CONFLICT'; END IF;
  RETURN cached.result;
 END IF;
 PERFORM set_config('ganpro.command',p_name,true);PERFORM set_config('ganpro.command_key',p_key::text,true);
 CASE p_name
 WHEN 'config.paddock' THEN result=public.ganpro_paddock_save(p_data);
 WHEN 'repro.service' THEN result=public.ganpro_service_create(p_data);
 WHEN 'stock.lot-save' THEN result=public.ganpro_lot_save(p_data);
 WHEN 'health.schedule-status' THEN result=public.ganpro_schedule_status(p_data);
 WHEN 'stock.generic' THEN result=public.ganpro_stock_generic(p_data);
 WHEN 'stock.readings' THEN result=public.ganpro_stock_readings(p_data);
 WHEN 'config.categories' THEN result=public.ganpro_config_categories(p_data);
 WHEN 'scenario.close' THEN result=public.ganpro_scenario_close(p_data);
 WHEN 'supply.open' THEN result=public.ganpro_supply_open(p_data);
 WHEN 'supply.purchase' THEN result=public.ganpro_supply_purchase(p_data);
 WHEN 'supply.consume' THEN result=public.ganpro_supply_consume(p_data);
 WHEN 'nutrition.formula' THEN result=public.ganpro_nutrition_formula(p_data);
 WHEN 'nutrition.deliver' THEN result=public.ganpro_nutrition_deliver(p_data);
 WHEN 'repro.cycle' THEN result=public.ganpro_repro_cycle(p_data);
 WHEN 'repro.stage' THEN result=public.ganpro_repro_stage(p_data);
 WHEN 'grazing.plan' THEN result=public.ganpro_grazing_plan(p_data);
 WHEN 'grazing.start' THEN result=public.ganpro_grazing_stage(p_data,false);
 WHEN 'grazing.finish' THEN result=public.ganpro_grazing_stage(p_data,true);
 WHEN 'inventory.close' THEN result=public.ganpro_inventory_close(p_data);
 WHEN 'bank.import' THEN result=public.ganpro_bank_import(p_data);
 WHEN 'bank.match' THEN result=public.ganpro_bank_match(p_data);
 WHEN 'scenario.save' THEN result=public.ganpro_scenario_save(p_data);
 WHEN 'document.attach' THEN result=public.ganpro_document_attach(p_data);

 WHEN 'stock.save' THEN result=public.ganpro_stock_save(p_data);
 WHEN 'stock.recat' THEN result=public.ganpro_stock_recat(p_data);
 WHEN 'stock.import' THEN result=public.ganpro_stock_import(p_data);
 WHEN 'stock.movement' THEN result=public.ganpro_stock_movement(p_data);
 WHEN 'finance.adopt' THEN result=public.ganpro_finance_adopt(p_data);
 WHEN 'finance.document' THEN result=public.ganpro_finance_document(p_data);
 WHEN 'finance.settle' THEN result=public.ganpro_finance_settle(p_data);
 WHEN 'finance.account' THEN result=public.ganpro_cash_account(p_data);
 WHEN 'finance.transfer' THEN result=public.ganpro_cash_transfer(p_data);
 WHEN 'finance.reverse' THEN result=public.ganpro_cash_reverse(p_data);
 WHEN 'finance.close' THEN result=public.ganpro_cash_close(p_data);
 WHEN 'finance.void' THEN result=public.ganpro_finance_void(p_data);
 WHEN 'map.save' THEN result=public.ganpro_map_save(p_data);
 WHEN 'health.apply' THEN result=public.ganpro_health_apply(p_data);
 WHEN 'company.funding' THEN result=public.ganpro_company_funding(p_data);
 WHEN 'counterparty.save' THEN result=public.ganpro_counterparty_save(p_data);
 WHEN 'batch' THEN result=public.ganpro_apply_batch(p_data);
 ELSE RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END CASE;
 INSERT INTO public.command_receipts(id,actor_id,command,fingerprint,result) VALUES(p_key,auth.uid(),p_name,fingerprint,result);
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_command(text,uuid,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ganpro_command(text,uuid,jsonb) TO authenticated;

NOTIFY pgrst, 'reload schema';

-- 20261124000070_saved_analysis.sql / SHA256 617f968891f3b645cf027c4c4668ba2e956e7f1e2d108edaba32c874ce758b6e
CREATE TABLE public.investigaciones(
 id text PRIMARY KEY DEFAULT gen_random_uuid()::text,parent_id text REFERENCES public.investigaciones(id),
 titulo text NOT NULL,pregunta text NOT NULL,metodo text NOT NULL,conclusion text,
 filtros jsonb NOT NULL,supuestos jsonb NOT NULL,fuentes jsonb NOT NULL,snapshot jsonb NOT NULL,
 actor_id uuid NOT NULL REFERENCES public.perfiles(id),fecha bigint NOT NULL DEFAULT public.ganpro_now_ms()
);
ALTER TABLE public.investigaciones ENABLE ROW LEVEL SECURITY;
CREATE POLICY analysis_read ON public.investigaciones FOR SELECT TO authenticated USING(public.ganpro_rol() IS NOT NULL);
CREATE FUNCTION public.ganpro_analysis_save(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=public AS $$
DECLARE from_ts bigint:=(d->>'desde')::bigint; to_ts bigint:=(d->>'hasta')::bigint; ident text;
 snap jsonb; sources jsonb:=coalesce(d->'fuentes','[]'); BEGIN
 IF nullif(trim(d->>'titulo'),'') IS NULL OR length(d->>'titulo')>200
 OR nullif(trim(d->>'pregunta'),'') IS NULL OR length(d->>'pregunta')>3000
 OR nullif(trim(d->>'metodo'),'') IS NULL OR length(d->>'metodo')>3000 OR length(d->>'conclusion')>5000
 OR from_ts IS NULL OR to_ts IS NULL OR from_ts>to_ts
 OR jsonb_typeof(sources)<>'array' OR jsonb_array_length(sources)>30
 OR jsonb_typeof(coalesce(d->'supuestos','{}'))<>'object' OR octet_length(d::text)>60000
 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(sources) src WHERE src->>'url' IS NULL OR src->>'url'!~'^https?://' OR nullif(trim(src->>'titulo'),'') IS NULL OR length(src->>'titulo')>300)
 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF d->>'lote_id' IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.lotes WHERE id=d->>'lote_id') THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 SELECT jsonb_build_object('version',1,'corte',public.ganpro_now_ms(),
 'animals',(SELECT coalesce(jsonb_agg(jsonb_build_object('id',id,'categoria',categoria,'estado',estado,'peso_actual',peso_actual,'lote_id',lote_id)),'[]')
 FROM public.animals WHERE estado='ACTIVO' AND (d->>'lote_id' IS NULL OR lote_id=d->>'lote_id')),
 'documentos',(SELECT coalesce(jsonb_agg(jsonb_build_object('id',id,'tipo',tipo,'categoria',categoria,'monto',monto,'fecha',fecha)),'[]')
 FROM public.movimientos_financieros WHERE fecha BETWEEN from_ts AND to_ts AND anulado_en IS NULL AND NOT es_inventario AND (d->>'lote_id' IS NULL OR lote_id=d->>'lote_id')),
 'precios',(SELECT coalesce(jsonb_agg(to_jsonb(p)),'[]') FROM (SELECT * FROM public.precios_mercado WHERE fecha<=public.ganpro_now_ms() ORDER BY fecha DESC LIMIT 1) p))
 INTO snap;
 INSERT INTO public.investigaciones(parent_id,titulo,pregunta,metodo,conclusion,filtros,supuestos,fuentes,snapshot,actor_id)
 VALUES(d->>'parent_id',d->>'titulo',d->>'pregunta',d->>'metodo',d->>'conclusion',
 jsonb_build_object('desde',from_ts,'hasta',to_ts,'lote_id',d->>'lote_id'),coalesce(d->'supuestos','{}'),sources,snap,auth.uid())
 RETURNING id INTO ident;
 RETURN jsonb_build_object('id',ident,'message','Análisis y datos de origen conservados');
END $$;
CREATE TRIGGER ganpro_audit AFTER INSERT ON public.investigaciones FOR EACH ROW EXECUTE FUNCTION public.ganpro_audit_row();
REVOKE ALL ON FUNCTION public.ganpro_analysis_save(jsonb) FROM PUBLIC;

-- 20261124000071_analysis_dispatcher.sql / SHA256 0f0d6afda6bc902a10fa3f4d9678f66391fd7dcc700e80ed05b6ee3a06684e62
CREATE OR REPLACE FUNCTION public.ganpro_command(p_name text,p_key uuid,p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE cached public.command_receipts; result jsonb; fingerprint text; BEGIN
 IF public.ganpro_rol()<>'admin' AND p_data->>'pagado' IS NOT NULL
 AND coalesce((p_data->>'pagado')::numeric,0)<>0 THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_lock();
 IF auth.uid() IS NULL OR coalesce(public.ganpro_rol(),'') NOT IN('admin','campo') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF (p_name LIKE 'bank.%' OR p_name IN('inventory.close','config.categories','company.funding','finance.account','finance.settle','finance.transfer','finance.reverse','finance.void','finance.close','finance.adopt')) AND public.ganpro_rol()<>'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF p_key IS NULL OR p_data IS NULL OR octet_length(p_data::text)>4000000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 fingerprint=encode(sha256(convert_to(p_name||':'||p_data::text,'UTF8')),'hex');
 SELECT * INTO cached FROM public.command_receipts WHERE id=p_key;
 IF FOUND THEN
  IF cached.actor_id<>auth.uid() OR cached.command<>p_name OR cached.fingerprint<>fingerprint THEN RAISE EXCEPTION 'GANPRO_IDEMPOTENCY_CONFLICT'; END IF;
  RETURN cached.result;
 END IF;
 PERFORM set_config('ganpro.command',p_name,true);PERFORM set_config('ganpro.command_key',p_key::text,true);
 CASE p_name
 WHEN 'config.paddock' THEN result=public.ganpro_paddock_save(p_data);
 WHEN 'repro.service' THEN result=public.ganpro_service_create(p_data);
 WHEN 'stock.lot-save' THEN result=public.ganpro_lot_save(p_data);
 WHEN 'health.schedule-status' THEN result=public.ganpro_schedule_status(p_data);
 WHEN 'stock.generic' THEN result=public.ganpro_stock_generic(p_data);
 WHEN 'stock.readings' THEN result=public.ganpro_stock_readings(p_data);
 WHEN 'config.categories' THEN result=public.ganpro_config_categories(p_data);
 WHEN 'scenario.close' THEN result=public.ganpro_scenario_close(p_data);
 WHEN 'supply.open' THEN result=public.ganpro_supply_open(p_data);
 WHEN 'supply.purchase' THEN result=public.ganpro_supply_purchase(p_data);
 WHEN 'supply.consume' THEN result=public.ganpro_supply_consume(p_data);
 WHEN 'nutrition.formula' THEN result=public.ganpro_nutrition_formula(p_data);
 WHEN 'nutrition.deliver' THEN result=public.ganpro_nutrition_deliver(p_data);
 WHEN 'repro.cycle' THEN result=public.ganpro_repro_cycle(p_data);
 WHEN 'repro.stage' THEN result=public.ganpro_repro_stage(p_data);
 WHEN 'grazing.plan' THEN result=public.ganpro_grazing_plan(p_data);
 WHEN 'grazing.start' THEN result=public.ganpro_grazing_stage(p_data,false);
 WHEN 'grazing.finish' THEN result=public.ganpro_grazing_stage(p_data,true);
 WHEN 'inventory.close' THEN result=public.ganpro_inventory_close(p_data);
 WHEN 'bank.import' THEN result=public.ganpro_bank_import(p_data);
 WHEN 'bank.match' THEN result=public.ganpro_bank_match(p_data);
 WHEN 'scenario.save' THEN result=public.ganpro_scenario_save(p_data);
 WHEN 'document.attach' THEN result=public.ganpro_document_attach(p_data);

 WHEN 'stock.save' THEN result=public.ganpro_stock_save(p_data);
 WHEN 'stock.recat' THEN result=public.ganpro_stock_recat(p_data);
 WHEN 'stock.import' THEN result=public.ganpro_stock_import(p_data);
 WHEN 'stock.movement' THEN result=public.ganpro_stock_movement(p_data);
 WHEN 'finance.adopt' THEN result=public.ganpro_finance_adopt(p_data);
 WHEN 'finance.document' THEN result=public.ganpro_finance_document(p_data);
 WHEN 'finance.settle' THEN result=public.ganpro_finance_settle(p_data);
 WHEN 'finance.account' THEN result=public.ganpro_cash_account(p_data);
 WHEN 'finance.transfer' THEN result=public.ganpro_cash_transfer(p_data);
 WHEN 'finance.reverse' THEN result=public.ganpro_cash_reverse(p_data);
 WHEN 'finance.close' THEN result=public.ganpro_cash_close(p_data);
 WHEN 'finance.void' THEN result=public.ganpro_finance_void(p_data);
 WHEN 'map.save' THEN result=public.ganpro_map_save(p_data);
 WHEN 'health.apply' THEN result=public.ganpro_health_apply(p_data);
 WHEN 'company.funding' THEN result=public.ganpro_company_funding(p_data);
 WHEN 'counterparty.save' THEN result=public.ganpro_counterparty_save(p_data);
 WHEN 'analysis.save' THEN result=public.ganpro_analysis_save(p_data);
 WHEN 'batch' THEN result=public.ganpro_apply_batch(p_data);
 ELSE RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END CASE;
 INSERT INTO public.command_receipts(id,actor_id,command,fingerprint,result) VALUES(p_key,auth.uid(),p_name,fingerprint,result);
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_command(text,uuid,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ganpro_command(text,uuid,jsonb) TO authenticated;

NOTIFY pgrst, 'reload schema';

-- 20261124000072_funding_corrections.sql / SHA256 c6075a6535575c33fc562a0027765b6ce9f66f7fdb0915e9948d400558c2861c
ALTER TABLE public.financiamientos ADD COLUMN anulado_en bigint;
ALTER TABLE public.movimientos_capital ADD COLUMN anulado_en bigint,
 ADD COLUMN interes_documento_id text REFERENCES public.movimientos_financieros(id);
CREATE FUNCTION public.ganpro_guard_capital_reversal() RETURNS trigger
LANGUAGE plpgsql SET search_path=public AS $$
DECLARE nature text; BEGIN
 IF NEW.reversa_de IS NOT NULL THEN
  SELECT naturaleza INTO nature FROM public.asientos_caja WHERE id=NEW.reversa_de;
  IF nature<>'OPERATIVO' AND current_setting('ganpro.command',true)<>'company.reverse' THEN RAISE EXCEPTION 'GANPRO_REVERSAL_REQUIRED'; END IF;
  NEW.naturaleza=nature;
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER capital_reversal BEFORE INSERT ON public.asientos_caja FOR EACH ROW EXECUTE FUNCTION public.ganpro_guard_capital_reversal();
CREATE FUNCTION public.ganpro_company_reverse(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=public AS $$
DECLARE movement public.movimientos_capital; loan public.financiamientos; entry public.asientos_caja;
 ts bigint:=(d->>'fecha')::bigint; refund text; payment record; BEGIN
 IF public.ganpro_rol()<>'admin' OR nullif(trim(d->>'motivo'),'') IS NULL THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_assert_open(ts);
 SELECT * INTO movement FROM public.movimientos_capital WHERE id=d->>'id' AND anulado_en IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 SELECT * INTO entry FROM public.asientos_caja WHERE id=movement.asiento_id;
 IF ts<entry.fecha THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
 IF movement.financiamiento_id IS NOT NULL THEN
  SELECT * INTO loan FROM public.financiamientos WHERE id=movement.financiamiento_id;
  IF movement.tipo='PRESTAMO' THEN
   IF loan.saldo<>loan.principal OR EXISTS(SELECT 1 FROM public.movimientos_capital WHERE financiamiento_id=loan.id AND tipo='CAPITAL' AND anulado_en IS NULL)
   THEN RAISE EXCEPTION 'GANPRO_REVERSAL_REQUIRED'; END IF;
   UPDATE public.financiamientos SET anulado_en=ts WHERE id=loan.id;
  ELSE
   IF loan.anulado_en IS NOT NULL OR loan.saldo+movement.capital>loan.principal THEN RAISE EXCEPTION 'GANPRO_REVERSAL_REQUIRED'; END IF;
   UPDATE public.financiamientos SET saldo=saldo+movement.capital WHERE id=loan.id;
  END IF;
 END IF;
 IF movement.interes_documento_id IS NOT NULL THEN
  PERFORM set_config('ganpro.command','finance.reverse',true);
  FOR payment IN SELECT * FROM public.asientos_caja a WHERE a.movimiento_id=movement.interes_documento_id AND reversa_de IS NULL
   AND NOT EXISTS(SELECT 1 FROM public.asientos_caja r WHERE r.reversa_de=a.id) LOOP
   PERFORM public.ganpro_cash_reverse(jsonb_build_object('id',payment.id,'fecha',ts,'motivo',d->>'motivo'));
  END LOOP;
  PERFORM set_config('ganpro.command','finance.void',true);
  PERFORM public.ganpro_finance_void(jsonb_build_object('id',movement.interes_documento_id,'fecha',ts,'motivo',d->>'motivo'));
  PERFORM set_config('ganpro.command','company.reverse',true);
 END IF;
 INSERT INTO public.asientos_caja(cuenta_id,monto,fecha,motivo,actor_id,reversa_de,naturaleza)
 VALUES(entry.cuenta_id,-entry.monto,ts,d->>'motivo',auth.uid(),entry.id,entry.naturaleza) RETURNING id INTO refund;
 UPDATE public.movimientos_capital SET anulado_en=ts WHERE id=movement.id;
 RETURN jsonb_build_object('id',refund,'message','Capital, intereses y caja revertidos con historial');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_guard_capital_reversal(),public.ganpro_company_reverse(jsonb) FROM PUBLIC;
CREATE OR REPLACE FUNCTION public.ganpro_company_funding(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=public AS $$
DECLARE kind text:=d->>'tipo'; amount numeric:=public.ganpro_money(d->>'monto');
 interest numeric:=coalesce((d->>'interes')::numeric,0); ts bigint:=(d->>'fecha')::bigint;
 loan public.financiamientos; entry_id text; loan_id text; result jsonb;
BEGIN
 IF public.ganpro_rol()<>'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_assert_open(ts);
 IF NOT EXISTS(SELECT 1 FROM public.cuentas_caja WHERE id=d->>'cuenta_id' AND fecha_apertura<=ts)
 OR nullif(trim(d->>'motivo'),'') IS NULL OR (kind<>'CAPITAL' AND interest<>0) OR interest<0 OR interest='NaN'::numeric
 THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 IF kind='PRESTAMO' THEN
  IF nullif(trim(d->>'acreedor'),'') IS NULL OR (d->>'vencimiento')::bigint<ts THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
  INSERT INTO public.financiamientos(acreedor,principal,saldo,fecha,vencimiento)
  VALUES(d->>'acreedor',amount,amount,ts,(d->>'vencimiento')::bigint) RETURNING id INTO loan_id;
 ELSIF kind='CAPITAL' THEN
  SELECT * INTO loan FROM public.financiamientos WHERE id=d->>'financiamiento_id';
  IF NOT FOUND OR loan.anulado_en IS NOT NULL OR amount>loan.saldo OR ts<loan.fecha THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
  loan_id=loan.id;
  UPDATE public.financiamientos SET saldo=saldo-amount WHERE id=loan.id;
 ELSIF kind NOT IN('APORTE','RETIRO') OR interest<>0 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT';
 END IF;
 INSERT INTO public.asientos_caja(cuenta_id,monto,fecha,motivo,actor_id,naturaleza)
 VALUES(d->>'cuenta_id',CASE WHEN kind IN('CAPITAL','RETIRO') THEN -amount ELSE amount END,
 ts,d->>'motivo',auth.uid(),kind) RETURNING id INTO entry_id;
 INSERT INTO public.movimientos_capital(financiamiento_id,asiento_id,tipo,capital,interes)
 VALUES(loan_id,entry_id,kind,amount,interest);
 IF interest>0 THEN
  PERFORM set_config('ganpro.command','finance.document',true);
  result=public.ganpro_finance_document(jsonb_build_object('tipo','GASTO','categoria','INTERESES',
   'monto',interest::text,'fecha',ts,'vencimiento',ts,'contraparte',loan.acreedor,
   'descripcion','Intereses de financiamiento '||loan_id,'pagado',interest::text,'cuenta_id',d->>'cuenta_id'));
  UPDATE public.movimientos_capital SET interes_documento_id=result->>'id' WHERE asiento_id=entry_id;
  PERFORM set_config('ganpro.command','company.funding',true);
 END IF;
 RETURN jsonb_build_object('id',entry_id,'message','Movimiento de capital y caja registrados','financiamiento_id',loan_id);
END $$;


-- 20261124000073_funding_treasury.sql / SHA256 30ba1f6e5e0d8ad0c08c607f36ccf8f6615ed46e1b80091bc3b4ed841522e442
ALTER FUNCTION public.ganpro_treasury_snapshot(bigint) RENAME TO ganpro_treasury_snapshot_v62;
CREATE FUNCTION public.ganpro_treasury_snapshot(p_as_of bigint DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE result jsonb; cutoff bigint; commitments jsonb; BEGIN
 result=public.ganpro_treasury_snapshot_v62(p_as_of);
 cutoff=(result->>'as_of')::bigint;
 SELECT coalesce(jsonb_agg(jsonb_build_object('id','capital:'||q.id,'tipo','GASTO','categoria','CAPITAL',
 'fecha',q.fecha,'vencimiento',q.vencimiento,'contraparte',q.acreedor,'descripcion','Capital pendiente del préstamo',
 'comprobante',NULL,'monto',q.principal::text,'pagado',(q.principal-q.pending)::text,'pendiente',q.pending::text)),'[]')
 INTO commitments FROM (
  SELECT f.*,f.principal-coalesce((SELECT sum(m.capital) FROM public.movimientos_capital m
   JOIN public.asientos_caja a ON a.id=m.asiento_id WHERE m.financiamiento_id=f.id AND m.tipo='CAPITAL'
   AND a.fecha<=cutoff AND (m.anulado_en IS NULL OR m.anulado_en>cutoff)),0) pending
  FROM public.financiamientos f WHERE f.fecha<=cutoff AND (f.anulado_en IS NULL OR f.anulado_en>cutoff)
 ) q WHERE q.pending>0;
 RETURN jsonb_set(result,'{documentos}',(result->'documentos')||commitments);
END $$;
REVOKE ALL ON FUNCTION public.ganpro_treasury_snapshot_v62(bigint),public.ganpro_treasury_snapshot(bigint) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.ganpro_treasury_snapshot_v62(bigint) FROM authenticated;
GRANT EXECUTE ON FUNCTION public.ganpro_treasury_snapshot(bigint) TO authenticated;

-- 20261124000074_v1_commands.sql / SHA256 ebdccacc8258a770d1033aa516effa9e6bb52580c4f00b80a8b10c236cae40ab
CREATE OR REPLACE FUNCTION public.ganpro_command(p_name text,p_key uuid,p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE cached public.command_receipts; result jsonb; fingerprint text; BEGIN
 IF public.ganpro_rol()<>'admin' AND p_data->>'pagado' IS NOT NULL
 AND coalesce((p_data->>'pagado')::numeric,0)<>0 THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_lock();
 IF auth.uid() IS NULL OR coalesce(public.ganpro_rol(),'') NOT IN('admin','campo') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF (p_name LIKE 'bank.%' OR p_name IN('inventory.close','config.categories','company.funding','company.reverse','finance.account','finance.settle','finance.transfer','finance.reverse','finance.void','finance.close','finance.adopt')) AND public.ganpro_rol()<>'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF p_key IS NULL OR p_data IS NULL OR octet_length(p_data::text)>4000000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 fingerprint=encode(sha256(convert_to(p_name||':'||p_data::text,'UTF8')),'hex');
 SELECT * INTO cached FROM public.command_receipts WHERE id=p_key;
 IF FOUND THEN
  IF cached.actor_id<>auth.uid() OR cached.command<>p_name OR cached.fingerprint<>fingerprint THEN RAISE EXCEPTION 'GANPRO_IDEMPOTENCY_CONFLICT'; END IF;
  RETURN cached.result;
 END IF;
 PERFORM set_config('ganpro.command',p_name,true);PERFORM set_config('ganpro.command_key',p_key::text,true);
 CASE p_name
 WHEN 'config.paddock' THEN result=public.ganpro_paddock_save(p_data);
 WHEN 'repro.service' THEN result=public.ganpro_service_create(p_data);
 WHEN 'stock.lot-save' THEN result=public.ganpro_lot_save(p_data);
 WHEN 'health.schedule-status' THEN result=public.ganpro_schedule_status(p_data);
 WHEN 'stock.generic' THEN result=public.ganpro_stock_generic(p_data);
 WHEN 'stock.readings' THEN result=public.ganpro_stock_readings(p_data);
 WHEN 'config.categories' THEN result=public.ganpro_config_categories(p_data);
 WHEN 'scenario.close' THEN result=public.ganpro_scenario_close(p_data);
 WHEN 'supply.open' THEN result=public.ganpro_supply_open(p_data);
 WHEN 'supply.purchase' THEN result=public.ganpro_supply_purchase(p_data);
 WHEN 'supply.consume' THEN result=public.ganpro_supply_consume(p_data);
 WHEN 'nutrition.formula' THEN result=public.ganpro_nutrition_formula(p_data);
 WHEN 'nutrition.deliver' THEN result=public.ganpro_nutrition_deliver(p_data);
 WHEN 'repro.cycle' THEN result=public.ganpro_repro_cycle(p_data);
 WHEN 'repro.stage' THEN result=public.ganpro_repro_stage(p_data);
 WHEN 'grazing.plan' THEN result=public.ganpro_grazing_plan(p_data);
 WHEN 'grazing.start' THEN result=public.ganpro_grazing_stage(p_data,false);
 WHEN 'grazing.finish' THEN result=public.ganpro_grazing_stage(p_data,true);
 WHEN 'inventory.close' THEN result=public.ganpro_inventory_close(p_data);
 WHEN 'bank.import' THEN result=public.ganpro_bank_import(p_data);
 WHEN 'bank.match' THEN result=public.ganpro_bank_match(p_data);
 WHEN 'scenario.save' THEN result=public.ganpro_scenario_save(p_data);
 WHEN 'document.attach' THEN result=public.ganpro_document_attach(p_data);

 WHEN 'stock.save' THEN result=public.ganpro_stock_save(p_data);
 WHEN 'stock.recat' THEN result=public.ganpro_stock_recat(p_data);
 WHEN 'stock.import' THEN result=public.ganpro_stock_import(p_data);
 WHEN 'stock.movement' THEN result=public.ganpro_stock_movement(p_data);
 WHEN 'finance.adopt' THEN result=public.ganpro_finance_adopt(p_data);
 WHEN 'finance.document' THEN result=public.ganpro_finance_document(p_data);
 WHEN 'finance.settle' THEN result=public.ganpro_finance_settle(p_data);
 WHEN 'finance.account' THEN result=public.ganpro_cash_account(p_data);
 WHEN 'finance.transfer' THEN result=public.ganpro_cash_transfer(p_data);
 WHEN 'finance.reverse' THEN result=public.ganpro_cash_reverse(p_data);
 WHEN 'finance.close' THEN result=public.ganpro_cash_close(p_data);
 WHEN 'finance.void' THEN result=public.ganpro_finance_void(p_data);
 WHEN 'map.save' THEN result=public.ganpro_map_save(p_data);
 WHEN 'health.apply-many' THEN result=public.ganpro_health_apply_many(p_data);
 WHEN 'health.apply' THEN result=public.ganpro_health_apply(p_data);
 WHEN 'company.funding' THEN result=public.ganpro_company_funding(p_data);
 WHEN 'counterparty.save' THEN result=public.ganpro_counterparty_save(p_data);
 WHEN 'analysis.save' THEN result=public.ganpro_analysis_save(p_data);
 WHEN 'company.reverse' THEN result=public.ganpro_company_reverse(p_data);
 WHEN 'batch' THEN result=public.ganpro_apply_batch(p_data);
 ELSE RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END CASE;
 INSERT INTO public.command_receipts(id,actor_id,command,fingerprint,result) VALUES(p_key,auth.uid(),p_name,fingerprint,result);
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_command(text,uuid,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ganpro_command(text,uuid,jsonb) TO authenticated;

NOTIFY pgrst, 'reload schema';
GRANT SELECT ON public.dispositivos_campo,public.terceros,public.financiamientos,public.movimientos_capital,public.investigaciones TO authenticated;
ALTER TABLE public.command_audit ADD COLUMN device_id uuid DEFAULT nullif(current_setting('ganpro.device',true),'')::uuid;

-- 20261124000075_mobile_health.sql / SHA256 07c64154d08962df14473ad83ac101a12e7853c7820205281bb91a55c2e22b7f
ALTER TABLE public.operation_logs ADD COLUMN notas text;
ALTER FUNCTION public.ganpro_health_apply(jsonb) RENAME TO ganpro_health_apply_v74;
CREATE FUNCTION public.ganpro_health_apply(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=public AS $$
DECLARE animal public.animals; supply text; BEGIN
 IF length(d->>'notas')>2000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 PERFORM set_config('ganpro.health_notes',coalesce(d->>'notas',''),true);
 IF d->>'animal_id' IS NOT NULL THEN
  SELECT * INTO animal FROM public.animals WHERE id=d->>'animal_id' AND estado='ACTIVO';
  IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_INACTIVE_ANIMAL'; END IF;
  d=d||jsonb_build_object('destino','animal','caravana',animal.id_caravana);
 END IF;
 IF d->>'insumo_id' IS NULL THEN
  SELECT id INTO supply FROM public.insumos_campo WHERE operation_id=d->>'operation_id' AND tipo='MEDICAMENTO';
  IF supply IS NOT NULL THEN d=d||jsonb_build_object('insumo_id',supply); END IF;
 END IF;
 RETURN public.ganpro_health_apply_v74(d);
END $$;
CREATE FUNCTION public.ganpro_health_notes() RETURNS trigger LANGUAGE plpgsql SET search_path=public AS $$
BEGIN NEW.notas=nullif(current_setting('ganpro.health_notes',true),''); RETURN NEW; END $$;
CREATE TRIGGER application_notes BEFORE INSERT ON public.operation_logs FOR EACH ROW EXECUTE FUNCTION public.ganpro_health_notes();
REVOKE ALL ON FUNCTION public.ganpro_health_notes() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.ganpro_health_apply_v74(jsonb),public.ganpro_health_apply(jsonb) FROM PUBLIC;
CREATE FUNCTION public.ganpro_v1_capabilities() RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
BEGIN
 IF public.ganpro_rol() IS NULL THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 RETURN jsonb_build_object('version',75,'device_commands',true,'measurements',true,'company',true,'analysis',true);
END $$;
REVOKE ALL ON FUNCTION public.ganpro_v1_capabilities() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ganpro_v1_capabilities() TO authenticated;
NOTIFY pgrst, 'reload schema';

-- 20261124000076_management_reads.sql / SHA256 2cbd57c743d13ac07fe10d9b27b8688ac568bdafc5392773ef697b8e7c09fe1b
CREATE FUNCTION public.ganpro_management_sections(p_keys text[]) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=public AS $$
DECLARE result jsonb:='{}'; t text; key_ text; rows_ jsonb; BEGIN
 IF public.ganpro_rol() IS NULL THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF p_keys IS NULL OR NOT p_keys<@ARRAY['insumos','partidas','consumos','ciclos','pastoreo','cierres','bancos','extractos','documentos'] THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 FOR t,key_ IN SELECT * FROM (VALUES('insumos_campo','insumos'),('insumo_partidas','partidas'),('insumo_movimientos','consumos'),
 ('repro_ciclos','ciclos'),('planes_pastoreo','pastoreo'),('inventario_cierres','cierres'),('banco_lineas','bancos'),
 ('banco_extractos','extractos'),('documentos_comprobantes','documentos')) v WHERE column2=ANY(p_keys) LOOP
  EXECUTE format('SELECT coalesce(jsonb_agg(to_jsonb(x)-''path''-''sha256''),''[]'') FROM public.%I x',t) INTO rows_;
  result=result||jsonb_build_object(key_,rows_);
 END LOOP;
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_management_sections(text[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ganpro_management_sections(text[]) TO authenticated;
NOTIFY pgrst, 'reload schema';

-- 20261124000077_capability_compatibility.sql / SHA256 64584f851a7050271f2f906e78aacde5ad1b4fc0fae959bc2a3ed91c4b27bf00
CREATE OR REPLACE FUNCTION public.ganpro_stock_capabilities() RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE dispatcher text; stock_ text; BEGIN
 IF auth.uid() IS NULL OR coalesce(public.ganpro_rol(),'') NOT IN('admin','campo','asesor') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 SELECT pg_get_functiondef('public.ganpro_command(text,uuid,jsonb)'::regprocedure) INTO dispatcher;
 SELECT pg_get_functiondef('public.ganpro_stock_movement(jsonb)'::regprocedure) INTO stock_;
 RETURN jsonb_build_object('version',60,'intake',position('WHEN ''stock.generic''' IN dispatcher)>0 AND to_regprocedure('public.ganpro_stock_generic(jsonb)') IS NOT NULL,'movement',position('jsonb_array_elements_text(d->''animal_ids'')' IN stock_)>0 AND position('desbaste_pct' IN stock_)>0 AND to_regprocedure('public.ganpro_finance_settle_v56(jsonb)') IS NOT NULL AND position('kg_facturados' IN pg_get_functiondef('public.ganpro_finance_document_v66(jsonb)'::regprocedure))>0,'lots',position('WHEN ''stock.lot-save''' IN dispatcher)>0 AND to_regprocedure('public.ganpro_lot_save(jsonb)') IS NOT NULL);
END $$;

NOTIFY pgrst, 'reload schema';

-- 20261124000078_group_health_commands.sql / SHA256 68fbfbb548cfa9baa74d029f495e45b282801d784d8629b8578e78ade3ff879c
CREATE FUNCTION public.ganpro_health_apply_many(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=public AS $$
DECLARE ident text; ids text[]; receipt jsonb; receipts jsonb:='[]'; BEGIN
 IF jsonb_typeof(d->'animal_ids')<>'array' THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 SELECT array_agg(value) INTO ids FROM jsonb_array_elements_text(d->'animal_ids');
 IF coalesce(cardinality(ids),0) NOT BETWEEN 1 AND 1000 OR
 EXISTS(SELECT 1 FROM unnest(ids) value GROUP BY value HAVING count(*)>1) THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 FOREACH ident IN ARRAY ids LOOP
  receipt=public.ganpro_health_apply((d-'animal_ids')||jsonb_build_object('animal_id',ident));
  receipts=receipts||jsonb_build_array(receipt);
 END LOOP;
 RETURN jsonb_build_object('message','Aplicación y destinatarios registrados','aplicaciones',receipts,'cantidad',cardinality(ids));
END $$;
REVOKE ALL ON FUNCTION public.ganpro_health_apply_many(jsonb) FROM PUBLIC;
NOTIFY pgrst, 'reload schema';

-- 20261124000079_company_assets.sql / SHA256 5e1e800b8d52db4153bef4f351675e7c05851dded042a6458b7be5bb4097d47a
CREATE TABLE public.activos_empresa(
 id text PRIMARY KEY DEFAULT gen_random_uuid()::text,nombre text NOT NULL CHECK(length(trim(nombre)) BETWEEN 1 AND 200),
 valor_origen numeric(16,2) NOT NULL CHECK(valor_origen>0),valor_residual numeric(16,2) NOT NULL CHECK(valor_residual>=0 AND valor_residual<=valor_origen),
 vida_util_meses int NOT NULL CHECK(vida_util_meses BETWEEN 1 AND 1200),primer_mes text NOT NULL CHECK(primer_mes~'^\d{4}-(0[1-9]|1[0-2])$'),
 notas text,actor_id uuid NOT NULL REFERENCES public.perfiles(id),created_at bigint NOT NULL DEFAULT public.ganpro_now_ms()
);
ALTER TABLE public.activos_empresa ENABLE ROW LEVEL SECURITY;
CREATE POLICY asset_read ON public.activos_empresa FOR SELECT TO authenticated USING(public.ganpro_rol() IS NOT NULL);
GRANT SELECT ON public.activos_empresa TO authenticated;
CREATE FUNCTION public.ganpro_asset_open(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=public AS $$
DECLARE ident text; first_date bigint; BEGIN
 IF public.ganpro_rol()<>'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF nullif(trim(d->>'nombre'),'') IS NULL OR (d->>'primer_mes') !~'^\d{4}-(0[1-9]|1[0-2])$'
 OR length(d->>'notas')>2000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 first_date=(extract(epoch FROM (((d->>'primer_mes')||'-01')::date::timestamp AT TIME ZONE 'America/Argentina/Buenos_Aires'))*1000)::bigint;
 IF EXISTS(SELECT 1 FROM public.cierres_caja WHERE hasta>=first_date) THEN RAISE EXCEPTION 'GANPRO_CLOSED_PERIOD'; END IF;
 INSERT INTO public.activos_empresa(nombre,valor_origen,valor_residual,vida_util_meses,primer_mes,notas,actor_id)
 VALUES(trim(d->>'nombre'),public.ganpro_money(d->>'valor_origen'),(d->>'valor_residual')::numeric,(d->>'vida_util_meses')::int,d->>'primer_mes',d->>'notas',auth.uid()) RETURNING id INTO ident;
 RETURN jsonb_build_object('id',ident,'message','Activo de apertura y política mensual registrados; caja conservada');
END $$;
CREATE TRIGGER ganpro_audit AFTER INSERT ON public.activos_empresa FOR EACH ROW EXECUTE FUNCTION public.ganpro_audit_row();
REVOKE ALL ON FUNCTION public.ganpro_asset_open(jsonb) FROM PUBLIC;

-- 20261124000080_asset_dispatcher.sql / SHA256 2e09287e221b73adcbc08a39aafbb28281bc3e480613a1e87ec88c0f4d24e23c
CREATE OR REPLACE FUNCTION public.ganpro_command(p_name text,p_key uuid,p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE cached public.command_receipts; result jsonb; fingerprint text; BEGIN
 IF public.ganpro_rol()<>'admin' AND p_data->>'pagado' IS NOT NULL
 AND coalesce((p_data->>'pagado')::numeric,0)<>0 THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_lock();
 IF auth.uid() IS NULL OR coalesce(public.ganpro_rol(),'') NOT IN('admin','campo') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF (p_name LIKE 'bank.%' OR p_name IN('inventory.close','config.categories','company.funding','company.reverse','company.asset-open','finance.account','finance.settle','finance.transfer','finance.reverse','finance.void','finance.close','finance.adopt')) AND public.ganpro_rol()<>'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF p_key IS NULL OR p_data IS NULL OR octet_length(p_data::text)>4000000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 fingerprint=encode(sha256(convert_to(p_name||':'||p_data::text,'UTF8')),'hex');
 SELECT * INTO cached FROM public.command_receipts WHERE id=p_key;
 IF FOUND THEN
  IF cached.actor_id<>auth.uid() OR cached.command<>p_name OR cached.fingerprint<>fingerprint THEN RAISE EXCEPTION 'GANPRO_IDEMPOTENCY_CONFLICT'; END IF;
  RETURN cached.result;
 END IF;
 PERFORM set_config('ganpro.command',p_name,true);PERFORM set_config('ganpro.command_key',p_key::text,true);
 CASE p_name
 WHEN 'config.paddock' THEN result=public.ganpro_paddock_save(p_data);
 WHEN 'repro.service' THEN result=public.ganpro_service_create(p_data);
 WHEN 'stock.lot-save' THEN result=public.ganpro_lot_save(p_data);
 WHEN 'health.schedule-status' THEN result=public.ganpro_schedule_status(p_data);
 WHEN 'stock.generic' THEN result=public.ganpro_stock_generic(p_data);
 WHEN 'stock.readings' THEN result=public.ganpro_stock_readings(p_data);
 WHEN 'config.categories' THEN result=public.ganpro_config_categories(p_data);
 WHEN 'scenario.close' THEN result=public.ganpro_scenario_close(p_data);
 WHEN 'supply.open' THEN result=public.ganpro_supply_open(p_data);
 WHEN 'supply.purchase' THEN result=public.ganpro_supply_purchase(p_data);
 WHEN 'supply.consume' THEN result=public.ganpro_supply_consume(p_data);
 WHEN 'nutrition.formula' THEN result=public.ganpro_nutrition_formula(p_data);
 WHEN 'nutrition.deliver' THEN result=public.ganpro_nutrition_deliver(p_data);
 WHEN 'repro.cycle' THEN result=public.ganpro_repro_cycle(p_data);
 WHEN 'repro.stage' THEN result=public.ganpro_repro_stage(p_data);
 WHEN 'grazing.plan' THEN result=public.ganpro_grazing_plan(p_data);
 WHEN 'grazing.start' THEN result=public.ganpro_grazing_stage(p_data,false);
 WHEN 'grazing.finish' THEN result=public.ganpro_grazing_stage(p_data,true);
 WHEN 'inventory.close' THEN result=public.ganpro_inventory_close(p_data);
 WHEN 'bank.import' THEN result=public.ganpro_bank_import(p_data);
 WHEN 'bank.match' THEN result=public.ganpro_bank_match(p_data);
 WHEN 'scenario.save' THEN result=public.ganpro_scenario_save(p_data);
 WHEN 'document.attach' THEN result=public.ganpro_document_attach(p_data);

 WHEN 'stock.save' THEN result=public.ganpro_stock_save(p_data);
 WHEN 'stock.recat' THEN result=public.ganpro_stock_recat(p_data);
 WHEN 'stock.import' THEN result=public.ganpro_stock_import(p_data);
 WHEN 'stock.movement' THEN result=public.ganpro_stock_movement(p_data);
 WHEN 'finance.adopt' THEN result=public.ganpro_finance_adopt(p_data);
 WHEN 'finance.document' THEN result=public.ganpro_finance_document(p_data);
 WHEN 'finance.settle' THEN result=public.ganpro_finance_settle(p_data);
 WHEN 'finance.account' THEN result=public.ganpro_cash_account(p_data);
 WHEN 'finance.transfer' THEN result=public.ganpro_cash_transfer(p_data);
 WHEN 'finance.reverse' THEN result=public.ganpro_cash_reverse(p_data);
 WHEN 'finance.close' THEN result=public.ganpro_cash_close(p_data);
 WHEN 'finance.void' THEN result=public.ganpro_finance_void(p_data);
 WHEN 'map.save' THEN result=public.ganpro_map_save(p_data);
 WHEN 'health.apply-many' THEN result=public.ganpro_health_apply_many(p_data);
 WHEN 'health.apply' THEN result=public.ganpro_health_apply(p_data);
 WHEN 'company.funding' THEN result=public.ganpro_company_funding(p_data);
 WHEN 'counterparty.save' THEN result=public.ganpro_counterparty_save(p_data);
 WHEN 'analysis.save' THEN result=public.ganpro_analysis_save(p_data);
 WHEN 'company.reverse' THEN result=public.ganpro_company_reverse(p_data);
 WHEN 'company.asset-open' THEN result=public.ganpro_asset_open(p_data);
 WHEN 'batch' THEN result=public.ganpro_apply_batch(p_data);
 ELSE RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END CASE;
 INSERT INTO public.command_receipts(id,actor_id,command,fingerprint,result) VALUES(p_key,auth.uid(),p_name,fingerprint,result);
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_command(text,uuid,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ganpro_command(text,uuid,jsonb) TO authenticated;

NOTIFY pgrst, 'reload schema';

-- 20261124000081_weight_review.sql / SHA256 999ed0822c8562bd9f87c2529346202c38afb4152f3857574e7edddb61ca3e3b
CREATE FUNCTION public.ganpro_weight_review(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=public AS $$
DECLARE weight public.eventos; origin text:=d->>'origen'; BEGIN
 IF public.ganpro_rol()<>'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF origin NOT IN('INDIVIDUAL','COLECTIVO','ESTIMADO') OR nullif(trim(d->>'motivo'),'') IS NULL OR length(d->>'motivo')>1000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 SELECT * INTO weight FROM public.eventos WHERE id=d->>'id' AND tipo IN('PESO_ORIGEN_PENDIENTE','PESO_ESTIMADO','PESAJE');
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 IF weight.server_updated_at IS DISTINCT FROM (d->>'expected_version')::bigint THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 IF weight.valor IS NULL OR weight.valor<=0 OR weight.valor>9999 OR weight.valor='NaN'::float8 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 UPDATE public.eventos SET tipo=CASE WHEN origin='INDIVIDUAL' THEN 'PESAJE' ELSE 'PESO_ESTIMADO' END,
 origen_peso=origin,notas=concat_ws(' · ',notas,'Procedencia revisada: '||(d->>'motivo')) WHERE id=weight.id;
 RETURN jsonb_build_object('id',weight.animal_id,'message','Procedencia del peso revisada con fecha y valor originales');
END $$;
CREATE FUNCTION public.ganpro_guard_weight_update() RETURNS trigger
LANGUAGE plpgsql SET search_path=public AS $$
BEGIN
 IF OLD.tipo IN('PESAJE','PESO_ESTIMADO','PESO_ORIGEN_PENDIENTE') AND
 (NEW.origen_peso IS DISTINCT FROM OLD.origen_peso OR NEW.tipo IS DISTINCT FROM OLD.tipo)
 AND current_setting('ganpro.command',true) IS DISTINCT FROM 'stock.weight-review' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF NEW.tipo='PESAJE' AND (NEW.valor IS NULL OR NEW.valor<=0 OR NEW.valor>9999 OR NEW.valor='NaN'::float8) THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER guard_weight_update BEFORE UPDATE ON public.eventos FOR EACH ROW EXECUTE FUNCTION public.ganpro_guard_weight_update();
REVOKE ALL ON FUNCTION public.ganpro_weight_review(jsonb),public.ganpro_guard_weight_update() FROM PUBLIC;

-- 20261124000082_weight_dispatcher.sql / SHA256 cb200f93f53563bcf374e811adc2e6999b82fd595d17724c041c01cb59eb9c8d
CREATE OR REPLACE FUNCTION public.ganpro_command(p_name text,p_key uuid,p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE cached public.command_receipts; result jsonb; fingerprint text; BEGIN
 IF public.ganpro_rol()<>'admin' AND p_data->>'pagado' IS NOT NULL
 AND coalesce((p_data->>'pagado')::numeric,0)<>0 THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_lock();
 IF auth.uid() IS NULL OR coalesce(public.ganpro_rol(),'') NOT IN('admin','campo') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF (p_name LIKE 'bank.%' OR p_name IN('inventory.close','config.categories','company.funding','company.reverse','company.asset-open','stock.weight-review','finance.account','finance.settle','finance.transfer','finance.reverse','finance.void','finance.close','finance.adopt')) AND public.ganpro_rol()<>'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF p_key IS NULL OR p_data IS NULL OR octet_length(p_data::text)>4000000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 fingerprint=encode(sha256(convert_to(p_name||':'||p_data::text,'UTF8')),'hex');
 SELECT * INTO cached FROM public.command_receipts WHERE id=p_key;
 IF FOUND THEN
  IF cached.actor_id<>auth.uid() OR cached.command<>p_name OR cached.fingerprint<>fingerprint THEN RAISE EXCEPTION 'GANPRO_IDEMPOTENCY_CONFLICT'; END IF;
  RETURN cached.result;
 END IF;
 PERFORM set_config('ganpro.command',p_name,true);PERFORM set_config('ganpro.command_key',p_key::text,true);
 CASE p_name
 WHEN 'config.paddock' THEN result=public.ganpro_paddock_save(p_data);
 WHEN 'repro.service' THEN result=public.ganpro_service_create(p_data);
 WHEN 'stock.lot-save' THEN result=public.ganpro_lot_save(p_data);
 WHEN 'health.schedule-status' THEN result=public.ganpro_schedule_status(p_data);
 WHEN 'stock.generic' THEN result=public.ganpro_stock_generic(p_data);
 WHEN 'stock.readings' THEN result=public.ganpro_stock_readings(p_data);
 WHEN 'config.categories' THEN result=public.ganpro_config_categories(p_data);
 WHEN 'scenario.close' THEN result=public.ganpro_scenario_close(p_data);
 WHEN 'supply.open' THEN result=public.ganpro_supply_open(p_data);
 WHEN 'supply.purchase' THEN result=public.ganpro_supply_purchase(p_data);
 WHEN 'supply.consume' THEN result=public.ganpro_supply_consume(p_data);
 WHEN 'nutrition.formula' THEN result=public.ganpro_nutrition_formula(p_data);
 WHEN 'nutrition.deliver' THEN result=public.ganpro_nutrition_deliver(p_data);
 WHEN 'repro.cycle' THEN result=public.ganpro_repro_cycle(p_data);
 WHEN 'repro.stage' THEN result=public.ganpro_repro_stage(p_data);
 WHEN 'grazing.plan' THEN result=public.ganpro_grazing_plan(p_data);
 WHEN 'grazing.start' THEN result=public.ganpro_grazing_stage(p_data,false);
 WHEN 'grazing.finish' THEN result=public.ganpro_grazing_stage(p_data,true);
 WHEN 'inventory.close' THEN result=public.ganpro_inventory_close(p_data);
 WHEN 'bank.import' THEN result=public.ganpro_bank_import(p_data);
 WHEN 'bank.match' THEN result=public.ganpro_bank_match(p_data);
 WHEN 'scenario.save' THEN result=public.ganpro_scenario_save(p_data);
 WHEN 'document.attach' THEN result=public.ganpro_document_attach(p_data);

 WHEN 'stock.save' THEN result=public.ganpro_stock_save(p_data);
 WHEN 'stock.recat' THEN result=public.ganpro_stock_recat(p_data);
 WHEN 'stock.import' THEN result=public.ganpro_stock_import(p_data);
 WHEN 'stock.movement' THEN result=public.ganpro_stock_movement(p_data);
 WHEN 'finance.adopt' THEN result=public.ganpro_finance_adopt(p_data);
 WHEN 'finance.document' THEN result=public.ganpro_finance_document(p_data);
 WHEN 'finance.settle' THEN result=public.ganpro_finance_settle(p_data);
 WHEN 'finance.account' THEN result=public.ganpro_cash_account(p_data);
 WHEN 'finance.transfer' THEN result=public.ganpro_cash_transfer(p_data);
 WHEN 'finance.reverse' THEN result=public.ganpro_cash_reverse(p_data);
 WHEN 'finance.close' THEN result=public.ganpro_cash_close(p_data);
 WHEN 'finance.void' THEN result=public.ganpro_finance_void(p_data);
 WHEN 'map.save' THEN result=public.ganpro_map_save(p_data);
 WHEN 'health.apply-many' THEN result=public.ganpro_health_apply_many(p_data);
 WHEN 'health.apply' THEN result=public.ganpro_health_apply(p_data);
 WHEN 'company.funding' THEN result=public.ganpro_company_funding(p_data);
 WHEN 'counterparty.save' THEN result=public.ganpro_counterparty_save(p_data);
 WHEN 'analysis.save' THEN result=public.ganpro_analysis_save(p_data);
 WHEN 'company.reverse' THEN result=public.ganpro_company_reverse(p_data);
 WHEN 'company.asset-open' THEN result=public.ganpro_asset_open(p_data);
 WHEN 'stock.weight-review' THEN result=public.ganpro_weight_review(p_data);
 WHEN 'batch' THEN result=public.ganpro_apply_batch(p_data);
 ELSE RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END CASE;
 INSERT INTO public.command_receipts(id,actor_id,command,fingerprint,result) VALUES(p_key,auth.uid(),p_name,fingerprint,result);
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_command(text,uuid,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ganpro_command(text,uuid,jsonb) TO authenticated;

CREATE OR REPLACE FUNCTION public.ganpro_v1_capabilities() RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
BEGIN
 IF public.ganpro_rol() IS NULL THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 RETURN jsonb_build_object('version',82,'device_commands',true,'measurements',true,'company',true,'analysis',true);
END $$;
NOTIFY pgrst, 'reload schema';

NOTIFY pgrst, 'reload schema';
COMMIT;
