-- Sólo lectura. Copiar completo en SQL Editor de la MISMA base que usa Vercel.
-- No inserta, elimina ni modifica registros.
WITH functions AS (
 SELECT p.proname,pg_get_functiondef(p.oid) definition
 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
 WHERE n.nspname='public' AND p.proname IN('ganpro_command','ganpro_stock_movement','ganpro_finance_void')
 AND p.prokind='f'
)
SELECT
 NOT EXISTS(SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND starts_with(p.proname,'ganpro_') AND has_function_privilege('anon',p.oid,'EXECUTE')) AS funciones_api_sin_acceso_anonimo,
 (SELECT coalesce(array_to_string(p.proconfig,',') LIKE '%extensions%',false) FROM pg_proc p WHERE p.oid=to_regprocedure('public.ganpro_device_register(uuid,text,uuid)')) AS runtime_83_compatible,
 to_regprocedure('public.ganpro_v1_capabilities()') IS NOT NULL AS contrato_82_instalado,
 to_regprocedure('public.ganpro_device_register(uuid,text,uuid)') IS NOT NULL AS dispositivos_66_instalados,
 to_regprocedure('public.ganpro_weight_review(jsonb)') IS NOT NULL AS revision_pesos_81_instalada,
 EXISTS(SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='eventos' AND column_name='origen_peso') AS procedencia_63_instalada,
 to_regclass('public.activos_empresa') IS NOT NULL AS activos_79_instalados,
 to_regprocedure('public.ganpro_analysis_capabilities()') IS NOT NULL AS analisis_62_instalado,
 to_regprocedure('public.ganpro_treasury_snapshot(bigint)') IS NOT NULL AS tesoreria_61_instalada,
 to_regprocedure('public.ganpro_stock_capabilities()') IS NOT NULL AS contrato_60_instalado,
 EXISTS(SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='inventario_cierres' AND column_name='receipt_tick') AS base_44_instalada,
 EXISTS(SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='animals' AND column_name='visual_pendiente') AS stock_sin_caravana_instalado,
 to_regprocedure('public.ganpro_stock_generic(jsonb)') IS NOT NULL AS alta_generica_instalada,
 EXISTS(SELECT 1 FROM functions WHERE proname='ganpro_command' AND definition LIKE '%WHEN ''stock.generic''%') AS manejador_reconoce_alta,
 EXISTS(SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='movimientos_financieros' AND column_name='modalidad_precio') AS cotizacion_instalada,
 EXISTS(SELECT 1 FROM functions WHERE proname='ganpro_stock_movement' AND position('jsonb_array_elements_text(d->''animal_ids'')' IN definition)>0) AS seleccion_por_ficha_instalada,
 to_regprocedure('public.ganpro_schedule_status(jsonb)') IS NOT NULL AS calendario_instalado,
 EXISTS(SELECT 1 FROM functions WHERE proname='ganpro_finance_void' AND definition LIKE '%GANPRO_TAG_REUSE_CONFLICT%') AS proteccion_historica_47_instalada;
