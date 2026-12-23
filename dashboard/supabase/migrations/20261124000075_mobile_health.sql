BEGIN;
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
COMMIT;
