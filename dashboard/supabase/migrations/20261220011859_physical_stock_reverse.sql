BEGIN;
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
COMMIT;
