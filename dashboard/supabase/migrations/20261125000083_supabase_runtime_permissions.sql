BEGIN;
SET LOCAL lock_timeout='5s';
SELECT pg_advisory_xact_lock(20261109,1);
DO $$ BEGIN
 IF to_regprocedure('public.ganpro_device_register(uuid,text,uuid)') IS NULL OR
 to_regprocedure('public.ganpro_weight_review(jsonb)') IS NULL THEN
 RAISE EXCEPTION 'Se requieren las migraciones 01–82 completas.'; END IF;
END $$;
-- Supabase grants functions directly to API roles, in addition to PUBLIC.
-- Internal helpers run as the command owner and must not become independent RPCs.
REVOKE CREATE ON SCHEMA public FROM PUBLIC,anon,authenticated;
DO $$ DECLARE fn record; signature text; BEGIN
 FOR fn IN SELECT p.oid::regprocedure AS signature FROM pg_proc p
 JOIN pg_namespace n ON n.oid=p.pronamespace
 WHERE n.nspname='public' AND starts_with(p.proname,'ganpro_') AND p.prokind='f' LOOP
  EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC,anon,authenticated,service_role',fn.signature);
  -- pgcrypto lives in extensions on Supabase and public in the original local schema.
  EXECUTE format('ALTER FUNCTION %s SET search_path=pg_catalog,public,extensions',fn.signature);
 END LOOP;
 FOREACH signature IN ARRAY ARRAY[
  'public.ganpro_rol()',
  'public.ganpro_command(text,uuid,jsonb)',
  'public.ganpro_ledger_snapshot(text)',
  'public.ganpro_treasury_snapshot(bigint)',
  'public.ganpro_management_snapshot()',
  'public.ganpro_management_sections(text[])',
  'public.ganpro_stock_capabilities()',
  'public.ganpro_analysis_capabilities()',
  'public.ganpro_v1_capabilities()',
  'public.ganpro_device_register(uuid,text,uuid)',
  'public.ganpro_device_revoke(uuid)'
 ] LOOP
  EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated',signature);
 END LOOP;
 FOREACH signature IN ARRAY ARRAY[
  'public.ganpro_sync_pull(bigint)',
  'public.ganpro_sync_push(jsonb,bigint)',
  'public.ganpro_device_exchange(text,text,bigint,jsonb)'
 ] LOOP
  EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO service_role',signature);
 END LOOP;
END $$;
NOTIFY pgrst,'reload schema';
COMMIT;
