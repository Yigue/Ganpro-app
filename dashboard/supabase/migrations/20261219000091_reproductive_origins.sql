BEGIN;
ALTER TABLE public.repro_ciclos ALTER COLUMN servicio_id DROP NOT NULL,ALTER COLUMN fecha_servicio DROP NOT NULL,
 ADD COLUMN origen text NOT NULL DEFAULT 'PROPIO' CHECK(origen IN('PROPIO','COMPRADA')),
 ADD COLUMN fecha_ingreso bigint,ADD COLUMN respaldo text;
ALTER TABLE public.repro_ciclos ADD CONSTRAINT cycle_origin CHECK(
 (origen='PROPIO' AND servicio_id IS NOT NULL AND fecha_servicio IS NOT NULL) OR
 (origen='COMPRADA' AND servicio_id IS NULL AND fecha_servicio IS NULL AND fecha_ingreso IS NOT NULL));
CREATE TABLE public.repro_crias(
 id text PRIMARY KEY DEFAULT gen_random_uuid()::text,ciclo_id text NOT NULL REFERENCES public.repro_ciclos(id),
 animal_id text NOT NULL UNIQUE REFERENCES public.animals(id),fecha_parto bigint NOT NULL,
 fecha_destete bigint,peso_destete numeric(10,2),CHECK(fecha_destete IS NULL OR fecha_destete>=fecha_parto)
);
INSERT INTO public.repro_crias(ciclo_id,animal_id,fecha_parto,fecha_destete,peso_destete)
 SELECT id,ternero_id,fecha_parto,fecha_destete,peso_destete FROM public.repro_ciclos WHERE ternero_id IS NOT NULL AND fecha_parto IS NOT NULL;
ALTER TABLE public.repro_crias ENABLE ROW LEVEL SECURITY;
CREATE POLICY offspring_read ON public.repro_crias FOR SELECT TO authenticated USING(public.ganpro_rol() IS NOT NULL);
GRANT SELECT ON public.repro_crias TO authenticated;
CREATE TRIGGER ganpro_audit AFTER INSERT OR UPDATE ON public.repro_crias FOR EACH ROW EXECUTE FUNCTION public.ganpro_audit_row();
CREATE FUNCTION public.ganpro_acquired_pregnancy(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
DECLARE mother public.animals; ts bigint:=(d->>'fecha')::bigint; ident text;
BEGIN
 PERFORM public.ganpro_assert_open(ts);
 SELECT * INTO mother FROM public.animals WHERE id=d->>'madre_id' AND estado='ACTIVO' AND sexo='H' AND categoria IN('Vaca','Vaquillona') FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_SEX_CATEGORY'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.movimientos_financieros WHERE id=mother.compra_movimiento_id AND categoria='COMPRA'
 AND fecha<=ts AND anulado_en IS NULL) THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 IF nullif(trim(d->>'notas'),'') IS NULL OR length(d->>'notas')>2000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF EXISTS(SELECT 1 FROM public.repro_ciclos WHERE madre_id=mother.id AND estado NOT IN('VACIA','DESTETADA','PERDIDA')) THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 INSERT INTO public.repro_ciclos(madre_id,origen,fecha_ingreso,estado,respaldo)
 VALUES(mother.id,'COMPRADA',ts,'PRENADA',d->>'notas') RETURNING id INTO ident;
 INSERT INTO public.eventos(animal_id,tipo,timestamp,notas) VALUES(mother.id,'PRENEZ_ADQUIRIDA',ts,d->>'notas');
 RETURN jsonb_build_object('id',ident,'message','Preñez adquirida registrada sin inventar servicio ni mejorar el índice de preñez propia');
END $$;
CREATE FUNCTION public.ganpro_parentage(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
DECLARE animal public.animals; parent public.animals; ident text; sex_ text; pair record;
BEGIN
 SELECT * INTO animal FROM public.animals WHERE id=d->>'id' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 IF animal.server_updated_at IS DISTINCT FROM (d->>'expected_version')::bigint THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 IF nullif(trim(d->>'notas'),'') IS NULL OR length(d->>'notas')>2000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 FOR pair IN SELECT * FROM (VALUES(d->>'madre_id','H'),(d->>'padre_id','M')) p(id,sex) LOOP
  ident=nullif(pair.id,'');sex_=pair.sex;
  IF ident IS NULL THEN CONTINUE; END IF;
  SELECT * INTO parent FROM public.animals WHERE id=ident AND sexo=sex_;
  IF NOT FOUND OR parent.id=animal.id THEN RAISE EXCEPTION 'GANPRO_SEX_CATEGORY'; END IF;
  IF parent.fecha_nacimiento IS NOT NULL AND animal.fecha_nacimiento IS NOT NULL AND parent.fecha_nacimiento>=animal.fecha_nacimiento THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
  IF EXISTS(WITH RECURSIVE ancestors AS(
   SELECT id,madre_id,padre_id FROM public.animals WHERE id=parent.id
   UNION SELECT p.id,p.madre_id,p.padre_id FROM public.animals p JOIN ancestors a ON p.id IN(a.madre_id,a.padre_id)
  ) SELECT 1 FROM ancestors WHERE id=animal.id) THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 END LOOP;
 UPDATE public.animals SET madre_id=nullif(d->>'madre_id',''),padre_id=nullif(d->>'padre_id','') WHERE id=animal.id;
 INSERT INTO public.eventos(animal_id,tipo,timestamp,notas) VALUES(animal.id,'GENEALOGIA',public.ganpro_now_ms(),d->>'notas');
 RETURN jsonb_build_object('id',animal.id,'message','Parentesco respaldado; identidad e historial conservados');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_acquired_pregnancy(jsonb),public.ganpro_parentage(jsonb) FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
