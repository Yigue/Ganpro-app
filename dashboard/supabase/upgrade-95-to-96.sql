-- GANPRO: base 01–95 completas. Ejecutar TODO junto; sin seed ni reset.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='180s';
SELECT pg_advisory_xact_lock(20261109,1);
DO $preflight$ BEGIN
 IF to_regprocedure('public.ganpro_finance_documents(bigint)') IS NULL OR
 to_regprocedure('public.ganpro_health_recipients_review(jsonb)') IS NULL OR
 to_regclass('public.repro_crias') IS NULL THEN RAISE EXCEPTION 'Se requiere la base 01–95 completa.'; END IF;
 IF to_regclass('public.stock_correcciones') IS NOT NULL OR EXISTS(SELECT 1 FROM information_schema.columns
 WHERE table_schema='public' AND ((table_name='eventos' AND column_name='correccion_de') OR
 (table_name='repro_crias' AND column_name='anulado_en'))) THEN RAISE EXCEPTION 'Hay cambios de correcciones físicas completos o parciales; no repetir el paquete.'; END IF;
END $preflight$;

-- 20261220011831_physical_correction_model.sql / SHA256 a2c15e6c9110c042da1b3a32364ee73b3f45d054fc67b0ef4fe5df84327a86a3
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

-- 20261220011859_physical_stock_reverse.sql / SHA256 8d87963ab1824fecad4e9cbf7afabb3664ec012b09120c8466068c22c091db06
CREATE FUNCTION public.ganpro_physical_reverse(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
DECLARE event_ public.eventos; move_ public.animal_movements; animal public.animals; original_ts bigint;
 ts bigint:=(d->>'fecha')::bigint; ident text; ref text;kind text;direction_ int;
BEGIN
 IF public.ganpro_rol() IS DISTINCT FROM 'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF d->>'origen'='TRASLADO' THEN
  SELECT * INTO move_ FROM public.animal_movements WHERE id=d->>'id' FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
  IF move_.server_updated_at IS DISTINCT FROM (d->>'expected_version')::bigint THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
  SELECT * INTO animal FROM public.animals WHERE id=move_.animal_id FOR UPDATE;
  original_ts=move_.fecha;ref='traslado:'||move_.id;kind='TRASLADO';direction_=0;
  IF animal.estado<>'ACTIVO' OR animal.lote_id IS DISTINCT FROM move_.lote_destino_id OR animal.potrero_id IS DISTINCT FROM move_.potrero_destino_id THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 ELSIF d->>'origen'='EVENTO' THEN
  SELECT * INTO event_ FROM public.eventos WHERE id=d->>'id' AND tipo IN('MUERTE','NACIMIENTO') FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
  IF event_.server_updated_at IS DISTINCT FROM (d->>'expected_version')::bigint THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
  SELECT * INTO animal FROM public.animals WHERE id=event_.animal_id FOR UPDATE;
  original_ts=event_.timestamp;ref='evento:'||event_.id;kind=event_.tipo;direction_=CASE WHEN kind='MUERTE' THEN 1 ELSE -1 END;
  IF (kind='MUERTE' AND animal.estado<>'MUERTO') OR (kind='NACIMIENTO' AND animal.estado<>'ACTIVO') THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
  IF kind='NACIMIENTO' AND EXISTS(SELECT 1 FROM public.repro_crias WHERE animal_id=animal.id AND anulado_en IS NULL) THEN RAISE EXCEPTION 'GANPRO_REPRO_CORRECTION'; END IF;
 ELSE RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF animal.id IS NULL THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 IF animal.server_updated_at IS DISTINCT FROM (d->>'animal_version')::bigint THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 IF EXISTS(SELECT 1 FROM public.eventos WHERE animal_id=animal.id AND timestamp>original_ts)
 OR EXISTS(SELECT 1 FROM public.animal_movements WHERE animal_id=animal.id AND fecha>original_ts)
 OR (kind='NACIMIENTO' AND (EXISTS(SELECT 1 FROM public.operation_logs WHERE animal_id=animal.id)
  OR EXISTS(SELECT 1 FROM public.aplicacion_animales WHERE animal_id=animal.id)))
 THEN RAISE EXCEPTION 'GANPRO_POSTERIOR_FACTS'; END IF;
 IF kind='MUERTE' AND EXISTS(SELECT 1 FROM public.animals WHERE id<>animal.id AND upper(trim(id_caravana))=upper(trim(animal.id_caravana)) AND estado NOT IN('VENDIDO','MUERTO')) THEN RAISE EXCEPTION 'GANPRO_TAG_REUSE_CONFLICT'; END IF;
 ident=public.ganpro_record_physical_correction(d,ref,kind,ARRAY[animal.id],original_ts,direction_);
 IF kind='TRASLADO' THEN
  INSERT INTO public.animal_movements(animal_id,lote_origen_id,lote_destino_id,potrero_origen_id,potrero_destino_id,fecha)
  VALUES(animal.id,animal.lote_id,move_.lote_origen_id,animal.potrero_id,move_.potrero_origen_id,ts);
  UPDATE public.animals SET lote_id=move_.lote_origen_id,potrero_id=move_.potrero_origen_id WHERE id=animal.id;
 ELSE UPDATE public.animals SET estado=CASE WHEN kind='MUERTE' THEN 'ACTIVO' ELSE 'DESCARTE' END WHERE id=animal.id; END IF;
 INSERT INTO public.eventos(animal_id,tipo,timestamp,valor,notas,correccion_de)
 VALUES(animal.id,CASE WHEN kind='TRASLADO' THEN 'ANULACION_TRASLADO' ELSE 'ANULACION' END,ts,direction_,'Corrección de '||ref||': '||(d->>'motivo'),event_.id);
 RETURN jsonb_build_object('id',animal.id,'correccion_id',ident,'message','Hecho corregido con historial; sin comprobante ni dinero nuevos');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_physical_reverse(jsonb) FROM PUBLIC,anon,authenticated,service_role;

-- 20261220012003_reproductive_birth_reverse.sql / SHA256 69d68c3883dd3ecba8d5cd26d55a250badb2f776a65a4bbbfa66b1efe0a7021b
ALTER TABLE public.repro_crias ADD COLUMN anulado_en bigint;
ALTER TABLE public.repro_ciclos ADD COLUMN version bigint NOT NULL DEFAULT public.ganpro_next_sync_ms();
CREATE FUNCTION public.ganpro_cycle_version() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
BEGIN NEW.version=public.ganpro_next_sync_ms();RETURN NEW;END $$;
CREATE TRIGGER cycle_version BEFORE UPDATE ON public.repro_ciclos FOR EACH ROW EXECUTE FUNCTION public.ganpro_cycle_version();
CREATE FUNCTION public.ganpro_repro_birth_reverse(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
DECLARE cycle public.repro_ciclos;child public.repro_crias;animal public.animals;ids text[]:='{}';ident text;ts bigint:=(d->>'fecha')::bigint;
BEGIN
 IF public.ganpro_rol() IS DISTINCT FROM 'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 SELECT * INTO cycle FROM public.repro_ciclos WHERE id=d->>'id' FOR UPDATE;
 IF NOT FOUND OR cycle.estado<>'PARIDA' THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 IF cycle.version IS DISTINCT FROM (d->>'expected_version')::bigint OR jsonb_typeof(d->'crias_version') IS DISTINCT FROM 'object' THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 FOR child IN SELECT * FROM public.repro_crias WHERE ciclo_id=cycle.id AND anulado_en IS NULL ORDER BY animal_id FOR UPDATE LOOP
  SELECT * INTO animal FROM public.animals WHERE id=child.animal_id FOR UPDATE;
  IF animal.estado<>'ACTIVO' OR child.fecha_destete IS NOT NULL OR animal.server_updated_at IS DISTINCT FROM (d->'crias_version'->>animal.id)::bigint THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
  IF EXISTS(SELECT 1 FROM public.eventos WHERE animal_id=animal.id AND timestamp>child.fecha_parto)
  OR EXISTS(SELECT 1 FROM public.animal_movements WHERE animal_id=animal.id)
  OR EXISTS(SELECT 1 FROM public.operation_logs WHERE animal_id=animal.id)
  OR EXISTS(SELECT 1 FROM public.aplicacion_animales WHERE animal_id=animal.id) THEN RAISE EXCEPTION 'GANPRO_POSTERIOR_FACTS'; END IF;
  ids=array_append(ids,animal.id);
 END LOOP;
 IF NOT EXISTS(SELECT 1 FROM public.animals WHERE id=cycle.madre_id AND estado='ACTIVO') THEN RAISE EXCEPTION 'GANPRO_INACTIVE_ANIMAL'; END IF;
 IF cardinality(ids)=0 THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 ident=public.ganpro_record_physical_correction(d,'parto:'||cycle.id||':'||cycle.fecha_parto,'PARTO',ids,cycle.fecha_parto,-1);
 UPDATE public.animals SET estado='DESCARTE' WHERE id=ANY(ids);
 INSERT INTO public.eventos(animal_id,tipo,timestamp,valor,notas,correccion_de) SELECT a.id,'ANULACION',ts,-1,'Reversión de parto '||cycle.id||': '||(d->>'motivo'),(SELECT id FROM public.eventos WHERE animal_id=a.id AND tipo='NACIMIENTO' AND timestamp=cycle.fecha_parto ORDER BY id LIMIT 1) FROM public.animals a WHERE a.id=ANY(ids);
 UPDATE public.repro_crias SET anulado_en=ts WHERE ciclo_id=cycle.id AND anulado_en IS NULL;
 UPDATE public.repro_ciclos SET estado='PRENADA',fecha_parto=NULL,ternero_id=NULL WHERE id=cycle.id;
 INSERT INTO public.eventos(animal_id,tipo,timestamp,notas) VALUES(cycle.madre_id,'ANULACION_PARTO',ts,d->>'motivo');
 RETURN jsonb_build_object('id',cycle.madre_id,'correccion_id',ident,'message','Parto y todas sus crías corregidos juntos; identidades e historia conservadas');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_cycle_version(),public.ganpro_repro_birth_reverse(jsonb) FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION public.ganpro_repro_stage(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
DECLARE cycle public.repro_ciclos; child public.repro_crias; animal public.animals;
 ts bigint:=(d->>'fecha')::bigint; weight numeric:=(d->>'peso')::numeric;
BEGIN
 IF d->>'etapa'='PARTO' THEN RETURN public.ganpro_repro_birth(d||jsonb_build_object('crias',jsonb_build_array(
  jsonb_build_object('caravana',d->>'caravana','sexo',d->>'sexo','peso',d->'peso')))); END IF;
 IF d->>'etapa'='PERDIDA' AND EXISTS(SELECT 1 FROM public.repro_crias c JOIN public.animals a ON a.id=c.animal_id
 WHERE c.ciclo_id=d->>'id' AND a.estado='ACTIVO') THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 IF d->>'etapa'<>'DESTETE' THEN RETURN public.ganpro_repro_stage_v83(d); END IF;
 PERFORM public.ganpro_assert_open(ts);
 SELECT * INTO cycle FROM public.repro_ciclos WHERE id=d->>'id' FOR UPDATE;
 IF NOT FOUND OR cycle.estado<>'PARIDA' THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 IF weight IS NULL OR weight<=0 OR weight>9999 OR weight='NaN'::numeric THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF nullif(d->>'ternero_id','') IS NULL AND (SELECT count(*) FROM public.repro_crias WHERE ciclo_id=cycle.id AND anulado_en IS NULL)>1 THEN RAISE EXCEPTION 'GANPRO_SELECT_CALF'; END IF;
 SELECT * INTO child FROM public.repro_crias WHERE ciclo_id=cycle.id AND anulado_en IS NULL AND animal_id=coalesce(nullif(d->>'ternero_id',''),cycle.ternero_id) FOR UPDATE;
 IF NOT FOUND OR child.fecha_destete IS NOT NULL THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 IF ts<child.fecha_parto OR EXISTS(SELECT 1 FROM public.eventos WHERE animal_id=child.animal_id AND timestamp>ts) THEN RAISE EXCEPTION 'GANPRO_POSTERIOR_FACTS'; END IF;
 SELECT * INTO animal FROM public.animals WHERE id=child.animal_id AND estado='ACTIVO';
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_INACTIVE_ANIMAL'; END IF;
 INSERT INTO public.eventos(animal_id,tipo,timestamp,valor,notas) VALUES(animal.id,'DESTETE',ts,weight,'Ciclo: '||cycle.id),(animal.id,'PESAJE',ts,weight,'Pesada individual de destete');
 UPDATE public.animals SET peso_actual=weight WHERE id=animal.id;
 UPDATE public.repro_crias SET fecha_destete=ts,peso_destete=weight WHERE id=child.id;
 IF NOT EXISTS(SELECT 1 FROM public.repro_crias c JOIN public.animals a ON a.id=c.animal_id WHERE c.ciclo_id=cycle.id AND c.anulado_en IS NULL AND c.fecha_destete IS NULL AND a.estado='ACTIVO') THEN
  UPDATE public.repro_ciclos SET estado='DESTETADA',fecha_destete=ts,peso_destete=(SELECT sum(peso_destete) FROM public.repro_crias WHERE ciclo_id=cycle.id AND anulado_en IS NULL) WHERE id=cycle.id;
 END IF;
 RETURN jsonb_build_object('id',animal.id,'message','Destete individual y peso registrados; restantes crías conservadas');
END $$;
CREATE OR REPLACE FUNCTION public.ganpro_management_sections(p_keys text[]) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,public,extensions AS $$
DECLARE result jsonb:='{}'; t text; key_ text; rows_ jsonb; BEGIN
 IF public.ganpro_rol() IS NULL THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF p_keys IS NULL OR NOT p_keys<@ARRAY['insumos','partidas','consumos','ciclos','pastoreo','cierres','bancos','extractos','documentos'] THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 FOR t,key_ IN SELECT * FROM (VALUES('insumos_campo','insumos'),('insumo_partidas','partidas'),('insumo_movimientos','consumos'),
 ('repro_ciclos','ciclos'),('planes_pastoreo','pastoreo'),('inventario_cierres','cierres'),('banco_lineas','bancos'),
 ('banco_extractos','extractos'),('documentos_comprobantes','documentos')) v WHERE column2=ANY(p_keys) LOOP
  IF t='repro_ciclos' THEN
   SELECT coalesce(jsonb_agg(to_jsonb(c)||jsonb_build_object('crias',(SELECT coalesce(jsonb_agg(to_jsonb(child)),'[]') FROM public.repro_crias child WHERE child.ciclo_id=c.id AND child.anulado_en IS NULL))),'[]') INTO rows_ FROM public.repro_ciclos c;
  ELSE
  EXECUTE format('SELECT coalesce(jsonb_agg(to_jsonb(x)-''path''-''sha256''),''[]'') FROM public.%I x',t) INTO rows_;
  END IF;
  result=result||jsonb_build_object(key_,rows_);
 END LOOP;
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_management_sections(text[]) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.ganpro_management_sections(text[]) TO authenticated;
REVOKE ALL ON FUNCTION public.ganpro_repro_stage(jsonb) FROM PUBLIC,anon,authenticated,service_role;

-- 20261220012140_physical_correction_dispatcher.sql / SHA256 33097c88a2a73d420ae12295faa0becab3342b08921e79922385cbbd41f4b490
CREATE OR REPLACE FUNCTION public.ganpro_command(p_name text,p_key uuid,p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,extensions AS $$
DECLARE cached public.command_receipts; result jsonb; fingerprint text; BEGIN
 IF public.ganpro_rol()<>'admin' AND p_data->>'pagado' IS NOT NULL
 AND coalesce((p_data->>'pagado')::numeric,0)<>0 THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_lock();
 IF auth.uid() IS NULL OR coalesce(public.ganpro_rol(),'') NOT IN('admin','campo') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF (p_name LIKE 'bank.%' OR p_name LIKE 'company.%' OR p_name IN('stock.movement-reverse','repro.birth-reverse','inventory.close','config.categories','company.funding','company.reverse','company.asset-open','stock.opening-review','stock.weight-discard','health.recipients-review','operations.review','budget.save','finance.retention-use','finance.liquidate','finance.offset','finance.offset-reverse','stock.weight-review','finance.account','finance.settle','finance.transfer','finance.reverse','finance.void','finance.close','finance.adopt')) AND public.ganpro_rol()<>'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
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
 WHEN 'finance.liquidate' THEN result=public.ganpro_finance_liquidate(p_data);
 WHEN 'finance.offset' THEN result=public.ganpro_finance_offset(p_data);
 WHEN 'finance.offset-reverse' THEN result=public.ganpro_offset_reverse(p_data);
 WHEN 'budget.save' THEN result=public.ganpro_budget_save(p_data);
 WHEN 'company.asset-purchase' THEN result=public.ganpro_asset_purchase(p_data);
 WHEN 'company.asset-revalue' THEN result=public.ganpro_asset_revalue(p_data);
 WHEN 'company.asset-dispose' THEN result=public.ganpro_asset_dispose(p_data);
 WHEN 'company.asset-reverse' THEN result=public.ganpro_asset_reverse(p_data);
 WHEN 'repro.acquired' THEN result=public.ganpro_acquired_pregnancy(p_data);
 WHEN 'repro.birth' THEN result=public.ganpro_repro_birth(p_data);
 WHEN 'repro.parentage' THEN result=public.ganpro_parentage(p_data);
 WHEN 'operations.review' THEN result=public.ganpro_review_save(p_data);
 WHEN 'finance.retention-use' THEN result=public.ganpro_retention_use(p_data);
 WHEN 'stock.opening-review' THEN result=public.ganpro_opening_review(p_data);
 WHEN 'stock.weight-discard' THEN result=public.ganpro_weight_discard(p_data);
 WHEN 'health.recipients-review' THEN result=public.ganpro_health_recipients_review(p_data);
 WHEN 'company.asset-cancel' THEN result=public.ganpro_asset_cancel(p_data);
 WHEN 'stock.movement-reverse' THEN result=public.ganpro_physical_reverse(p_data);
 WHEN 'repro.birth-reverse' THEN result=public.ganpro_repro_birth_reverse(p_data);
 WHEN 'batch' THEN result=public.ganpro_apply_batch(p_data);
 ELSE RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END CASE;
 INSERT INTO public.command_receipts(id,actor_id,command,fingerprint,result) VALUES(p_key,auth.uid(),p_name,fingerprint,result);
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_command(text,uuid,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.ganpro_command(text,uuid,jsonb) TO authenticated;

CREATE OR REPLACE FUNCTION public.ganpro_v1_capabilities() RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,extensions AS $$
BEGIN
 IF public.ganpro_rol() IS NULL THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 RETURN jsonb_build_object('version',96,'physical_corrections',true,'liquidations',true,'device_commands',true,'measurements',true,'company',true,'analysis',true);
END $$;
GRANT EXECUTE ON FUNCTION public.ganpro_v1_capabilities() TO authenticated;
CREATE OR REPLACE FUNCTION public.ganpro_operations_status(p_kind text DEFAULT 'PESO',p_after text DEFAULT '',p_limit int DEFAULT 50) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,public,extensions AS $$
DECLARE rows_ jsonb; totals jsonb; receipts jsonb; devices jsonb; reviews jsonb;
BEGIN
 IF public.ganpro_rol() IS DISTINCT FROM 'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF p_kind IS NULL OR p_kind NOT IN('PESO','ALTA','SANIDAD','FINANZAS') OR p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 100 OR p_after IS NULL OR length(p_after)>200 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 SELECT coalesce(jsonb_agg(to_jsonb(p) ORDER BY id),'[]') INTO rows_ FROM(SELECT * FROM public.ganpro_pending_records() WHERE tipo=p_kind AND id>p_after ORDER BY id LIMIT p_limit) p;
 SELECT coalesce(jsonb_object_agg(tipo,n),'{}') INTO totals FROM(SELECT tipo,count(*) n FROM public.ganpro_pending_records() GROUP BY tipo) p;
 SELECT coalesce(jsonb_agg(to_jsonb(p)),'[]') INTO receipts FROM(SELECT id,command,actor_id,created_at FROM public.command_receipts WHERE command<>'config.device-register' ORDER BY created_at DESC,id DESC LIMIT 30) p;
 SELECT coalesce(jsonb_agg(jsonb_build_object('id',id,'nombre',nombre,'usuario_id',usuario_id,'revocado_en',revocado_en,'ultimo_intercambio',ultimo_intercambio,'ultima_accion',ultima_accion)),'[]') INTO devices FROM public.dispositivos_campo;
 SELECT coalesce(jsonb_agg(to_jsonb(p)),'[]') INTO reviews FROM public.revisiones_operativas p;
 RETURN jsonb_build_object('version',96,'fecha',public.ganpro_now_ms(),'tipo',p_kind,'filas',rows_,'totales',totals,'recibos',receipts,'dispositivos',devices,'revisiones',reviews);
END $$;
REVOKE ALL ON FUNCTION public.ganpro_operations_status(text,text,int) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.ganpro_operations_status(text,text,int) TO authenticated;
NOTIFY pgrst, 'reload schema';

NOTIFY pgrst, 'reload schema';
COMMIT;
