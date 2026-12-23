def build_v1(root,files,number,section):
    # V1 corrections require a complete 62 baseline and preserve every original identity.
    parts=["""-- GANPRO: base 01–62 completas. Ejecutar TODO junto.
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
    """]
    parts[0]=parts[0].replace('\n    ','\n')
    parts.extend(section(p) for p in files if 63<=number(p)<=82)
    parts.append("\nNOTIFY pgrst, 'reload schema';\nCOMMIT;\n")
    out=root.parent/'upgrade-62-to-82.sql';out.write_text(''.join(parts));print(out,out.stat().st_size)



def build_completion(root,files,number,section):
    # Complete runtime 83 baseline only; never replay on a partially upgraded installation.
    parts=["""-- GANPRO: base 01–83 completas. Ejecutar TODO junto; respaldo y ensayo previos.
    BEGIN;
    SET LOCAL lock_timeout='5s';
    SET LOCAL statement_timeout='180s';
    SELECT pg_advisory_xact_lock(20261109,1);
    DO $preflight$ BEGIN
     IF to_regprocedure('public.ganpro_v1_capabilities()') IS NULL OR
     to_regprocedure('public.ganpro_device_exchange(text,text,bigint,jsonb)') IS NULL OR
     to_regclass('public.activos_empresa') IS NULL OR to_regclass('public.investigaciones') IS NULL
     THEN RAISE EXCEPTION 'Se requieren las migraciones 01–83 completas.'; END IF;
     IF EXISTS(SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
     WHERE n.nspname='public' AND starts_with(p.proname,'ganpro_') AND has_function_privilege('anon',p.oid,'EXECUTE'))
     THEN RAISE EXCEPTION 'Falta el aislamiento de permisos 83. Revisar antes de continuar.'; END IF;
     IF to_regclass('public.compensaciones_documentos') IS NOT NULL OR to_regclass('public.presupuestos_empresa') IS NOT NULL
     OR to_regclass('public.activo_eventos') IS NOT NULL OR to_regclass('public.repro_crias') IS NOT NULL
     OR to_regclass('public.revisiones_operativas') IS NOT NULL OR
     EXISTS(SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='movimientos_financieros' AND column_name='es_capital')
     THEN RAISE EXCEPTION 'Hay cambios 84+. No repetir el paquete; revisar la instalación parcial.'; END IF;
    END $preflight$;
    """]
    parts[0]=parts[0].replace('\n    ','\n')
    parts.extend(section(p) for p in files if 84<=number(p)<=95)
    parts.append("\nNOTIFY pgrst, 'reload schema';\nCOMMIT;\n")
    out=root.parent/'upgrade-83-to-95.sql';out.write_text(''.join(parts));print(out,out.stat().st_size)


def build_physical(root,files,section):
    parts=["""-- GANPRO: base 01–95 completas. Ejecutar TODO junto; sin seed ni reset.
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
"""]
    suffixes=('_physical_correction_model.sql','_physical_stock_reverse.sql','_reproductive_birth_reverse.sql','_physical_correction_dispatcher.sql')
    selected=[path for path in files if path.name.endswith(suffixes)]
    if len(selected)!=4:raise ValueError('Exactly four physical correction migrations required')
    parts.extend(section(path) for path in selected)
    parts.append("\nNOTIFY pgrst, 'reload schema';\nCOMMIT;\n")
    out=root.parent/'upgrade-95-to-96.sql';out.write_text(''.join(parts));print(out,out.stat().st_size)


def build_nutrition(root, files, section):
    selected = [path for path in files if path.name.endswith('_nutrition_formula_revision_guard.sql')]
    if len(selected) != 1:
        raise ValueError('Exactly one nutrition revision migration required')
    body = """-- GANPRO: base 01–96 completas. Respaldo y ensayo previos; sin seed ni reset.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='180s';
SELECT pg_advisory_xact_lock(20261109,1);
""" + section(selected[0]) + "\nNOTIFY pgrst, 'reload schema';\nCOMMIT;\n"
    out = root.parent / 'upgrade-96-to-97.sql'
    out.write_text(body)
    print(out, out.stat().st_size)
