-- GANPRO: base 01–96 completas. Respaldo y ensayo previos; sin seed ni reset.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='180s';
SELECT pg_advisory_xact_lock(20261109,1);

-- 20261220203551_nutrition_formula_revision_guard.sql / SHA256 45f06978838b1e427533c4f6cb2278258eaca9dff09942417be8ce3c4ecdaa46
DO $$ BEGIN
 IF to_regprocedure('public.ganpro_nutrition_deliver(jsonb)') IS NULL
 OR to_regprocedure('public.ganpro_physical_reverse(jsonb)') IS NULL
 OR EXISTS(SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='raciones' AND column_name='formula_version') THEN
  RAISE EXCEPTION 'GANPRO_BASE_OR_PARTIAL_MIGRATION';
 END IF;
END $$;
ALTER TABLE public.raciones ADD COLUMN formula_version bigint NOT NULL DEFAULT 0 CHECK(formula_version>=0);
CREATE FUNCTION public.ganpro_recipe_version_guard() RETURNS trigger
LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
BEGIN
 IF (TG_OP='INSERT' AND NEW.formula_version<>0)
 OR (TG_OP='UPDATE' AND NEW.formula_version IS DISTINCT FROM OLD.formula_version AND pg_trigger_depth()<2) THEN
  RAISE EXCEPTION 'GANPRO_MANAGED_STOCK';
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER ganpro_recipe_version_guard BEFORE INSERT OR UPDATE OF formula_version ON public.raciones
FOR EACH ROW EXECUTE FUNCTION public.ganpro_recipe_version_guard();
CREATE FUNCTION public.ganpro_recipe_revision() RETURNS trigger
LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
BEGIN
 IF TG_OP<>'INSERT' THEN
  UPDATE public.raciones SET formula_version=formula_version+1,updated_at=public.ganpro_now_ms() WHERE id=OLD.racion_id;
 END IF;
 IF TG_OP='INSERT' THEN
  UPDATE public.raciones SET formula_version=formula_version+1,updated_at=public.ganpro_now_ms() WHERE id=NEW.racion_id;
 ELSIF TG_OP='UPDATE' AND NEW.racion_id IS DISTINCT FROM OLD.racion_id THEN
  UPDATE public.raciones SET formula_version=formula_version+1,updated_at=public.ganpro_now_ms() WHERE id=NEW.racion_id;
 END IF;
 IF TG_OP='DELETE' THEN RETURN OLD; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER ganpro_recipe_revision AFTER INSERT OR UPDATE OR DELETE ON public.racion_ingredientes
FOR EACH ROW EXECUTE FUNCTION public.ganpro_recipe_revision();
ALTER FUNCTION public.ganpro_nutrition_deliver(jsonb) RENAME TO ganpro_nutrition_deliver_v96;
CREATE FUNCTION public.ganpro_nutrition_deliver(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
DECLARE current_version bigint;
BEGIN
 IF d ? 'formula_version' THEN
  IF jsonb_typeof(d->'formula_version')<>'number' OR (d->>'formula_version') !~ '^[0-9]+$' THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
  SELECT formula_version INTO current_version FROM public.raciones WHERE id=d->>'racion_id' FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
  IF current_version::numeric<>(d->>'formula_version')::numeric THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 END IF;
 RETURN public.ganpro_nutrition_deliver_v96(d);
END $$;
REVOKE ALL ON FUNCTION public.ganpro_recipe_version_guard(),public.ganpro_recipe_revision(),public.ganpro_nutrition_deliver(jsonb),public.ganpro_nutrition_deliver_v96(jsonb) FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION public.ganpro_v1_capabilities() RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,extensions AS $$
BEGIN
 IF public.ganpro_rol() IS NULL THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 RETURN jsonb_build_object('version',97,'nutrition_version_guard',true,'physical_corrections',true,'liquidations',true,'device_commands',true,'measurements',true,'company',true,'analysis',true);
END $$;
REVOKE ALL ON FUNCTION public.ganpro_v1_capabilities() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.ganpro_v1_capabilities() TO authenticated;
NOTIFY pgrst, 'reload schema';

NOTIFY pgrst, 'reload schema';
COMMIT;
