BEGIN;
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
COMMIT;
