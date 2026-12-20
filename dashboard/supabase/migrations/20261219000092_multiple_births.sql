BEGIN;
CREATE FUNCTION public.ganpro_repro_birth(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
DECLARE cycle public.repro_ciclos; mother public.animals; ts bigint:=(d->>'fecha')::bigint;
 item jsonb; tag text; calf_id text; first_id text; children jsonb:='[]';
BEGIN
 PERFORM public.ganpro_assert_open(ts);
 SELECT * INTO cycle FROM public.repro_ciclos WHERE id=d->>'id' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 IF cycle.estado<>'PRENADA' THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 IF ts<coalesce(cycle.fecha_tacto,cycle.fecha_ingreso,cycle.fecha_servicio) THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
 IF jsonb_typeof(d->'crias') IS DISTINCT FROM 'array' OR jsonb_array_length(d->'crias') NOT BETWEEN 1 AND 3 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 SELECT * INTO mother FROM public.animals WHERE id=cycle.madre_id AND estado='ACTIVO' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_INACTIVE_ANIMAL'; END IF;
 SELECT lote_id,potrero_id INTO mother.lote_id,mother.potrero_id FROM public.ganpro_animals_at(ts) WHERE id=mother.id;
 FOR item IN SELECT * FROM jsonb_array_elements(d->'crias') LOOP
  IF item->>'sexo' IS NULL OR item->>'sexo' NOT IN('M','H') OR length(item->>'caravana')>100
  OR (item->>'peso' IS NOT NULL AND ((item->>'peso')::numeric<=0 OR (item->>'peso')::numeric>9999 OR (item->>'peso')::numeric='NaN'::numeric))
  THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
  tag=upper(coalesce(nullif(trim(item->>'caravana'),''),'SIN-CARAVANA-'||gen_random_uuid()::text));
  PERFORM public.ganpro_stock_movement(jsonb_build_object('tipo','NACIMIENTO','fecha',ts,'caravanas',jsonb_build_array(tag),
  'sexo',item->>'sexo','categoria',CASE WHEN item->>'sexo'='M' THEN 'Ternero' ELSE 'Ternera' END,
  'kg',item->'peso','lote_destino_id',mother.lote_id,'potrero_destino_id',mother.potrero_id));
  SELECT id INTO calf_id FROM public.animals WHERE id_caravana=tag AND estado='ACTIVO';
  UPDATE public.animals SET madre_id=mother.id,padre_id=cycle.padre_id WHERE id=calf_id;
  INSERT INTO public.repro_crias(ciclo_id,animal_id,fecha_parto) VALUES(cycle.id,calf_id,ts);
  first_id=coalesce(first_id,calf_id);children=children||jsonb_build_array(calf_id);
 END LOOP;
 UPDATE public.repro_ciclos SET estado='PARIDA',fecha_parto=ts,ternero_id=first_id WHERE id=cycle.id;
 INSERT INTO public.eventos(animal_id,tipo,timestamp,notas) VALUES(mother.id,'PARTO',ts,'Crías: '||children::text);
 RETURN jsonb_build_object('id',mother.id,'crias',children,'message','Parto y todas las crías registrados juntos en stock');
END $$;
ALTER FUNCTION public.ganpro_repro_stage(jsonb) RENAME TO ganpro_repro_stage_v83;
CREATE FUNCTION public.ganpro_repro_stage(d jsonb) RETURNS jsonb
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
 IF nullif(d->>'ternero_id','') IS NULL AND (SELECT count(*) FROM public.repro_crias WHERE ciclo_id=cycle.id)>1 THEN RAISE EXCEPTION 'GANPRO_SELECT_CALF'; END IF;
 SELECT * INTO child FROM public.repro_crias WHERE ciclo_id=cycle.id AND animal_id=coalesce(nullif(d->>'ternero_id',''),cycle.ternero_id) FOR UPDATE;
 IF NOT FOUND OR child.fecha_destete IS NOT NULL THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 IF ts<child.fecha_parto OR EXISTS(SELECT 1 FROM public.eventos WHERE animal_id=child.animal_id AND timestamp>ts) THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
 SELECT * INTO animal FROM public.animals WHERE id=child.animal_id AND estado='ACTIVO';
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_INACTIVE_ANIMAL'; END IF;
 INSERT INTO public.eventos(animal_id,tipo,timestamp,valor,notas) VALUES(animal.id,'DESTETE',ts,weight,'Ciclo: '||cycle.id),(animal.id,'PESAJE',ts,weight,'Pesada individual de destete');
 UPDATE public.animals SET peso_actual=weight WHERE id=animal.id;
 UPDATE public.repro_crias SET fecha_destete=ts,peso_destete=weight WHERE id=child.id;
 IF NOT EXISTS(SELECT 1 FROM public.repro_crias c JOIN public.animals a ON a.id=c.animal_id WHERE c.ciclo_id=cycle.id AND c.fecha_destete IS NULL AND a.estado='ACTIVO') THEN
  UPDATE public.repro_ciclos SET estado='DESTETADA',fecha_destete=ts,peso_destete=(SELECT sum(peso_destete) FROM public.repro_crias WHERE ciclo_id=cycle.id) WHERE id=cycle.id;
 END IF;
 RETURN jsonb_build_object('id',animal.id,'message','Destete individual y peso registrados; restantes crías conservadas');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_repro_birth(jsonb),public.ganpro_repro_stage_v83(jsonb),public.ganpro_repro_stage(jsonb) FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
