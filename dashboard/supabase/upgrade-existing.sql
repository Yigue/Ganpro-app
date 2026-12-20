-- GANPRO-APP / dashboard — actualizar una base existente (originales 01–04).
-- Generado desde las migraciones del dashboard, sin seed ni datos demo.
-- Antes: respaldo y prueba sobre una copia. Ejecutar TODO junto en SQL Editor.
-- Una sola transacción: cualquier error revierte los cambios de este script.
-- Si hay migraciones parcialmente aplicadas, se detiene sin adivinar ni borrar.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '180s';
SELECT pg_advisory_xact_lock(20261109,1);
DO $ganpro_preflight$
DECLARE ident text;
BEGIN
 FOREACH ident IN ARRAY ARRAY['public.animals','public.lotes','public.potreros','public.eventos','public.animal_movements','public.perfiles','public.establecimiento','public.categorias_config','public.movimientos_financieros','public.operations_catalog','public.operation_logs','public.scheduled_operations','public.suplementos','public.raciones','public.racion_ingredientes','public.servicios','public.revisacion_toros','public.sigsa_stock','public.potrero_feeding_logs','public.sync_tombstones'] LOOP
  IF to_regclass(ident) IS NULL THEN RAISE EXCEPTION 'Falta la tabla base %. No se aplicó la actualización. No ejecute seed ni recree tablas; revise el esquema original.',ident; END IF;
 END LOOP;
 FOREACH ident IN ARRAY ARRAY['public.ganpro_rol()','public.ganpro_now_ms()','public.ganpro_sync_tables()','public.ganpro_sync_pull(bigint)','public.ganpro_sync_push(jsonb,bigint)','public.ganpro_crear_perfil()','public.ganpro_enable_sync(text)'] LOOP
  IF to_regprocedure(ident) IS NULL THEN RAISE EXCEPTION 'Falta la función base %. No se aplicó la actualización.',ident; END IF;
 END LOOP;
 FOREACH ident IN ARRAY ARRAY['public.command_receipts','public.command_audit','public.cuentas_caja','public.asientos_caja','public.cierres_caja','public.sync_clock','public.sync_push_receipts','public.insumos_campo','public.aplicacion_animales'] LOOP
  IF to_regclass(ident) IS NOT NULL THEN RAISE EXCEPTION 'Ya existe %. Puede haber actualizaciones completas o parciales. Este script no modificó nada: revise las migraciones aplicadas antes de continuar.',ident; END IF;
 END LOOP;
 IF EXISTS(SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND ((table_name='movimientos_financieros' AND column_name IN('ledger_version','es_inventario')) OR (table_name='potreros' AND column_name='map_version') OR (table_name='animals' AND column_name IN('venta_movimiento_id','compra_movimiento_id')))) THEN
  RAISE EXCEPTION 'La base contiene columnas de una actualización parcial. No se modificó nada. Revise el estado antes de continuar.';
 END IF;
 IF (to_regclass('public.escenarios') IS NULL)<>(to_regclass('public.escenario_lineas') IS NULL) THEN RAISE EXCEPTION 'El módulo de proyecciones está aplicado parcialmente. No se modificó nada.'; END IF;
END
$ganpro_preflight$;

DO $ganpro_optional_05$
BEGIN
 IF to_regclass('public.escenarios') IS NULL THEN
  EXECUTE $ganpro_original_05$
-- Módulo Proyección: escenarios guardados para comparar entre sí y con el resultado real.

create table public.escenarios (
  id text primary key default gen_random_uuid()::text,
  tipo text not null check (tipo in ('negocio', 'peso', 'plan', 'cria')),
  nombre text not null,
  fecha bigint not null default public.ganpro_now_ms(),
  lote_id text,
  estado text not null default 'PROYECTADO' check (estado in ('PROYECTADO', 'EN_CURSO', 'CERRADO')),
  supuestos jsonb not null default '{}',
  resultado jsonb not null default '{}',
  resultado_real jsonb,
  escenario_real_id text references public.escenarios (id) on delete set null,
  created_at bigint not null default public.ganpro_now_ms(),
  updated_at bigint not null default public.ganpro_now_ms()
);
create index on public.escenarios (tipo, fecha);

create table public.escenario_lineas (
  id text primary key default gen_random_uuid()::text,
  escenario_id text not null references public.escenarios (id) on delete cascade,
  mes text not null check (mes ~ '^\d{4}-\d{2}$'),
  tipo text not null check (tipo in ('VENTA', 'COMPRA')),
  categoria text not null,
  cabezas int not null check (cabezas > 0),
  kg double precision,
  precio_kg double precision,
  monto double precision,
  movimiento_id text,
  created_at bigint not null default public.ganpro_now_ms(),
  updated_at bigint not null default public.ganpro_now_ms()
);
create index on public.escenario_lineas (escenario_id);

select public.ganpro_enable_sync(t) from unnest(array['escenarios', 'escenario_lineas']) t;

do $$
declare t text;
begin
  foreach t in array array['escenarios', 'escenario_lineas'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy ganpro_select on public.%I for select to authenticated using (public.ganpro_rol() is not null)', t);
    execute format('create policy ganpro_insert on public.%I for insert to authenticated with check (public.ganpro_rol() in (''admin'', ''campo''))', t);
    execute format('create policy ganpro_update on public.%I for update to authenticated using (public.ganpro_rol() in (''admin'', ''campo'')) with check (public.ganpro_rol() in (''admin'', ''campo''))', t);
    execute format('create policy ganpro_delete on public.%I for delete to authenticated using (public.ganpro_rol() in (''admin'', ''campo''))', t);
  end loop;
end $$;

$ganpro_original_05$;
 END IF;
END
$ganpro_optional_05$;

-- 20261109000006_commands_ledger.sql / SHA256 00726657d4c5ddd2e08a2e29dceedad0d4af46f091987f70b521b80f2cb4c0cf
-- Ganpro is a shared establishment (id=1), not an organization model from another application.
CREATE TABLE public.command_receipts (
 id uuid PRIMARY KEY, actor_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
 command text NOT NULL, fingerprint text NOT NULL, result jsonb NOT NULL,
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE public.command_audit (
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, actor_id uuid,
 source text NOT NULL, table_name text NOT NULL, record_id text NOT NULL,
 previous jsonb, next jsonb, command_key text,
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX ON public.command_audit(table_name, record_id, created_at);
CREATE TABLE public.cuentas_caja (
 id text PRIMARY KEY DEFAULT gen_random_uuid()::text, nombre text NOT NULL UNIQUE,
 saldo_inicial numeric(16,2) NOT NULL, fecha_apertura bigint NOT NULL,
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE public.asientos_caja (
 id text PRIMARY KEY DEFAULT gen_random_uuid()::text,
 cuenta_id text NOT NULL REFERENCES public.cuentas_caja(id) ON DELETE RESTRICT,
 movimiento_id text REFERENCES public.movimientos_financieros(id) ON DELETE RESTRICT,
 transferencia_id uuid, reversa_de text UNIQUE REFERENCES public.asientos_caja(id) ON DELETE RESTRICT,
 monto numeric(16,2) NOT NULL CHECK(monto<>0), fecha bigint NOT NULL,
 motivo text, actor_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX ON public.asientos_caja(movimiento_id,fecha);
CREATE INDEX ON public.asientos_caja(cuenta_id,fecha);
CREATE TABLE public.cierres_caja (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), hasta bigint NOT NULL,
 actor_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.movimientos_financieros
 ADD COLUMN ledger_version int NOT NULL DEFAULT 0 CHECK(ledger_version IN(0,1)),
 ADD COLUMN vencimiento bigint, ADD COLUMN contraparte text,
 ADD COLUMN centro_costo text, ADD COLUMN anulado_en bigint,
 ADD COLUMN animal_ids text[],
 ADD COLUMN saldo_previo_conciliado numeric(16,2) NOT NULL DEFAULT 0,
 ADD COLUMN adopcion_fecha bigint;
ALTER TABLE public.animals ADD COLUMN venta_movimiento_id text REFERENCES public.movimientos_financieros(id) ON DELETE RESTRICT,
 ADD COLUMN compra_movimiento_id text REFERENCES public.movimientos_financieros(id) ON DELETE RESTRICT;
ALTER TABLE public.potreros ADD COLUMN map_version int NOT NULL DEFAULT 0,
 ADD COLUMN perimetro_m numeric(14,2), ADD COLUMN tipo_potrero text NOT NULL DEFAULT 'SIN_DATOS',
 ADD COLUMN capacidad_cabezas int CHECK(capacidad_cabezas>=0),
 ADD COLUMN estado_forraje text NOT NULL DEFAULT 'SIN_DATOS',
 ADD COLUMN agua boolean, ADD COLUMN sombra boolean,
 ADD COLUMN notas text;
-- Never infer historic payments or change mobile timestamps on legacy movements.
DO $$ DECLARE t text; BEGIN
 FOREACH t IN ARRAY ARRAY['command_receipts','command_audit','cuentas_caja','asientos_caja','cierres_caja'] LOOP
  EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY',t);
  IF t<>'command_receipts' THEN
   EXECUTE format('CREATE POLICY staff_read ON public.%I FOR SELECT TO authenticated USING (public.ganpro_rol() IS NOT NULL)',t);
  END IF;
 END LOOP;
END $$;
GRANT SELECT ON public.command_audit,public.cuentas_caja,public.asientos_caja,public.cierres_caja TO authenticated;

-- 20261109000007_lock_audit.sql / SHA256 34efc3fac9cfcb8a1f238f712e80d331064cf8c3f4e7887b3eca4329ebcce3f4
CREATE FUNCTION public.ganpro_lock() RETURNS void LANGUAGE sql AS $$ SELECT pg_advisory_xact_lock(20261109,1) $$;
CREATE FUNCTION public.ganpro_lock_statement() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
BEGIN PERFORM public.ganpro_lock(); RETURN NULL; END $$;
CREATE FUNCTION public.ganpro_audit_row() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
BEGIN
 INSERT INTO public.command_audit(actor_id,source,table_name,record_id,previous,next,command_key)
 VALUES(auth.uid(),coalesce(nullif(current_setting('ganpro.command',true),''),'sync-or-rest'),TG_TABLE_NAME,
 coalesce(to_jsonb(NEW)->>'id',to_jsonb(OLD)->>'id',to_jsonb(NEW)->>'categoria',to_jsonb(OLD)->>'categoria'),
 CASE WHEN TG_OP<>'INSERT' THEN to_jsonb(OLD)-'server_created_at'-'server_updated_at' ELSE NULL END,
 CASE WHEN TG_OP<>'DELETE' THEN to_jsonb(NEW)-'server_created_at'-'server_updated_at' ELSE NULL END,
 nullif(current_setting('ganpro.command_key',true),''));
 RETURN coalesce(NEW,OLD);
END $$;
DO $$ DECLARE t text; BEGIN
 FOREACH t IN ARRAY ARRAY['animals','animal_movements','eventos','operation_logs','movimientos_financieros','potreros','lotes','cuentas_caja','asientos_caja','cierres_caja'] LOOP
  EXECUTE format('CREATE TRIGGER ganpro_lock_write BEFORE INSERT OR UPDATE OR DELETE ON public.%I FOR EACH STATEMENT EXECUTE FUNCTION public.ganpro_lock_statement()',t);
  EXECUTE format('CREATE TRIGGER ganpro_audit AFTER INSERT OR UPDATE OR DELETE ON public.%I FOR EACH ROW EXECUTE FUNCTION public.ganpro_audit_row()',t);
 END LOOP;
END $$;
CREATE FUNCTION public.ganpro_assert_open(p_date bigint) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
 IF p_date IS NULL OR p_date<=0 OR p_date>public.ganpro_now_ms()+86400000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF EXISTS(SELECT 1 FROM public.cierres_caja WHERE hasta>=p_date) THEN RAISE EXCEPTION 'GANPRO_CLOSED_PERIOD'; END IF;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_lock(),public.ganpro_lock_statement(),public.ganpro_audit_row(),public.ganpro_assert_open(bigint) FROM PUBLIC;
-- User RPC helpers call this with owner privileges; authenticated REST is still protected by RLS.

-- 20261109000008_stock_integrity.sql / SHA256 05230c0c9515f2670f175c9bf235c2e3dc26d2fa40cfadd3cf231d35d6d45e0c
DO $$ BEGIN
 IF EXISTS(SELECT 1 FROM public.animals WHERE estado NOT IN('VENDIDO','MUERTO') GROUP BY upper(trim(id_caravana)) HAVING count(*)>1)
 OR EXISTS(SELECT 1 FROM public.animals WHERE nullif(trim(rfid),'') IS NOT NULL GROUP BY trim(rfid) HAVING count(*)>1) THEN
  RAISE EXCEPTION 'Reconcile duplicate visual/RFID identities before migrating; no data was merged';
 END IF;
END $$;
CREATE UNIQUE INDEX animals_visual_identity ON public.animals(upper(trim(id_caravana))) WHERE estado NOT IN('VENDIDO','MUERTO');
CREATE UNIQUE INDEX animals_rfid_identity ON public.animals(trim(rfid)) WHERE nullif(trim(rfid),'') IS NOT NULL;
CREATE FUNCTION public.ganpro_validate_animal() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE expected_sex text; BEGIN
 IF nullif(trim(NEW.id_caravana),'') IS NULL OR NEW.sexo NOT IN('M','H') OR NEW.estado NOT IN('ACTIVO','VENDIDO','MUERTO','DESCARTE')
 OR (NEW.peso_actual IS NOT NULL AND (NEW.peso_actual<=0 OR NEW.peso_actual>9999 OR NEW.peso_actual='NaN'::float8)) THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 SELECT sexo INTO expected_sex FROM public.categorias_config WHERE categoria=NEW.categoria;
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 IF expected_sex IS NOT NULL AND expected_sex<>NEW.sexo THEN RAISE EXCEPTION 'GANPRO_SEX_CATEGORY'; END IF;
 IF coalesce(current_setting('ganpro.command',true),'')<>'sync' AND (NEW.lote_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.lotes WHERE id=NEW.lote_id)
 OR NEW.potrero_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.potreros WHERE id=NEW.potrero_id)) THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 IF TG_OP='UPDATE' AND NEW.estado<>OLD.estado AND coalesce(current_setting('ganpro.command',true),'') NOT IN('stock.movement','finance.void','sync') THEN
  RAISE EXCEPTION 'GANPRO_INACTIVE_ANIMAL';
 END IF;
 NEW.id_caravana=upper(trim(NEW.id_caravana)); NEW.rfid=nullif(trim(NEW.rfid),'');
 RETURN NEW;
END $$;
CREATE TRIGGER ganpro_validate_animal BEFORE INSERT OR UPDATE ON public.animals FOR EACH ROW EXECUTE FUNCTION public.ganpro_validate_animal();
-- Visual identifiers are reserved while in stock; sold/dead history keeps its original number.
-- NOT VALID preserves pre-existing orphans for explicit reconciliation while protecting all new writes.
ALTER TABLE public.animals ADD CONSTRAINT animal_lot_ref FOREIGN KEY(lote_id) REFERENCES public.lotes(id) DEFERRABLE INITIALLY DEFERRED NOT VALID;
ALTER TABLE public.animals ADD CONSTRAINT animal_paddock_ref FOREIGN KEY(potrero_id) REFERENCES public.potreros(id) DEFERRABLE INITIALLY DEFERRED NOT VALID;
ALTER TABLE public.eventos ADD CONSTRAINT event_animal_ref FOREIGN KEY(animal_id) REFERENCES public.animals(id) DEFERRABLE INITIALLY DEFERRED NOT VALID;
ALTER TABLE public.animal_movements ADD CONSTRAINT movement_animal_ref FOREIGN KEY(animal_id) REFERENCES public.animals(id) DEFERRABLE INITIALLY DEFERRED NOT VALID;
REVOKE ALL ON FUNCTION public.ganpro_validate_animal() FROM PUBLIC;

-- 20261109000009_batch.sql / SHA256 c840263f432419a9ee6c7cf1c42f4fa073b80a4131b4e07595aa2f01ef81f551
CREATE FUNCTION public.ganpro_apply_batch(p_data jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE item jsonb; t text; d jsonb; cols text; sets text; affected int; version bigint; BEGIN
 IF jsonb_typeof(p_data)<>'array' OR jsonb_array_length(p_data)>2000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 FOR item IN SELECT value FROM jsonb_array_elements(p_data) LOOP
  t=item->>'table'; d=item->'data';
  IF t<>ALL(ARRAY['operation_logs','scheduled_operations','operations_catalog','condicion_corporal','protocolos_iatf','etapas_protocolo','servicios','revisacion_toros','suplementos','raciones','racion_ingredientes','potrero_feeding_logs','sigsa_stock','escenarios','escenario_lineas','precios_mercado']) THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
  IF item->>'mode'='delete' THEN
   IF t='animals' THEN RAISE EXCEPTION 'GANPRO_INACTIVE_ANIMAL'; END IF;
   EXECUTE format('DELETE FROM public.%I WHERE id=$1',t) USING item->>'id';
  ELSIF item->>'mode' IN('insert','update') AND jsonb_typeof(d)='object' THEN
   IF d ?| ARRAY['server_created_at','server_updated_at','synced_at'] THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
   SELECT string_agg(format('%I',key),',') INTO cols FROM jsonb_object_keys(d) key;
   IF cols IS NULL OR length(cols)>3000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
   IF item->>'mode'='insert' THEN
    EXECUTE format('INSERT INTO public.%I (%s) SELECT %s FROM jsonb_populate_record(NULL::public.%I,$1)',t,cols,cols,t) USING d;
   ELSE
    IF d ? 'id' THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
    IF t='animals' AND NOT item ? 'expected' THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
    IF item ? 'expected' THEN
     EXECUTE format('SELECT server_updated_at FROM public.%I WHERE id=$1',t) INTO version USING item->>'id';
     IF version IS DISTINCT FROM (item->>'expected')::bigint THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
    END IF;
    SELECT string_agg(format('%I=r.%I',key,key),',') INTO sets FROM jsonb_object_keys(d) key;
    EXECUTE format('UPDATE public.%I x SET %s FROM jsonb_populate_record(NULL::public.%I,$1) r WHERE x.id=$2',t,sets,t) USING d,item->>'id';
    GET DIAGNOSTICS affected=ROW_COUNT;
    IF affected<>1 THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
   END IF;
  ELSE RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 END LOOP;
 RETURN jsonb_build_object('message','Guardado');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_apply_batch(jsonb) FROM PUBLIC;

-- 20261109000010_stock_save.sql / SHA256 5689e78098da91a4681412e13e0dca7bb8446227b454bb9e762c07ecfab1184a
CREATE FUNCTION public.ganpro_stock_save(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE a public.animals; previous public.animals; ident text:=coalesce(nullif(d->>'id',''),gen_random_uuid()::text); ts bigint:=public.ganpro_now_ms(); BEGIN
 SELECT * INTO previous FROM public.animals WHERE id=ident;
 IF FOUND THEN
  IF NOT d ? 'expected_version' OR previous.server_updated_at<>(d->>'expected_version')::bigint THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
  IF coalesce(d->>'estado',previous.estado)<>previous.estado THEN RAISE EXCEPTION 'GANPRO_INACTIVE_ANIMAL'; END IF;
  UPDATE public.animals SET id_caravana=d->>'id_caravana',rfid=nullif(d->>'rfid',''),sexo=d->>'sexo',categoria=d->>'categoria',
   raza=nullif(d->>'raza',''),fecha_nacimiento=(d->>'fecha_nacimiento')::bigint,peso_actual=(d->>'peso_actual')::float8,
   lote_id=nullif(d->>'lote_id',''),potrero_id=nullif(d->>'potrero_id','') WHERE id=ident RETURNING * INTO a;
 ELSE
  IF d ? 'id' THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
  INSERT INTO public.animals(id,id_caravana,rfid,sexo,categoria,raza,fecha_nacimiento,peso_actual,lote_id,potrero_id)
  VALUES(ident,d->>'id_caravana',nullif(d->>'rfid',''),d->>'sexo',d->>'categoria',nullif(d->>'raza',''),(d->>'fecha_nacimiento')::bigint,
   (d->>'peso_actual')::float8,nullif(d->>'lote_id',''),nullif(d->>'potrero_id','')) RETURNING * INTO a;
 END IF;
 IF a.fecha_nacimiento>ts THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF previous.id IS NOT NULL AND (a.lote_id IS DISTINCT FROM previous.lote_id OR a.potrero_id IS DISTINCT FROM previous.potrero_id) THEN
  IF previous.estado<>'ACTIVO' THEN RAISE EXCEPTION 'GANPRO_INACTIVE_ANIMAL'; END IF;
  INSERT INTO public.animal_movements(animal_id,lote_origen_id,lote_destino_id,potrero_origen_id,potrero_destino_id,fecha)
  VALUES(ident,previous.lote_id,a.lote_id,previous.potrero_id,a.potrero_id,ts);
 END IF;
 IF a.peso_actual IS NOT NULL AND a.peso_actual IS DISTINCT FROM previous.peso_actual THEN
  INSERT INTO public.eventos(animal_id,tipo,valor,timestamp) VALUES(ident,'PESAJE',a.peso_actual,ts);
 END IF;
 RETURN jsonb_build_object('id',ident,'message','Animal guardado');
END $$;
CREATE FUNCTION public.ganpro_stock_recat(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE item jsonb; a public.animals; cfg public.categorias_config; BEGIN
 IF jsonb_array_length(d)>1000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 FOR item IN SELECT value FROM jsonb_array_elements(d) LOOP
  SELECT * INTO a FROM public.animals WHERE id=item->>'id' AND estado='ACTIVO';
  IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_INACTIVE_ANIMAL'; END IF;
  SELECT * INTO cfg FROM public.categorias_config WHERE categoria=a.categoria;
  IF cfg.recategoriza_a IS DISTINCT FROM item->>'categoria' OR a.fecha_nacimiento IS NULL
   OR (public.ganpro_now_ms()-a.fecha_nacimiento)/86400000.0/30.4375<cfg.edad_recategorizacion_meses THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
  UPDATE public.animals SET categoria=cfg.recategoriza_a WHERE id=a.id;
  INSERT INTO public.eventos(animal_id,tipo,notas,timestamp) VALUES(a.id,'RECATEGORIZACION',a.categoria||' → '||cfg.recategoriza_a,public.ganpro_now_ms());
 END LOOP;
 RETURN jsonb_build_object('message','Recategorización guardada');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_stock_save(jsonb),public.ganpro_stock_recat(jsonb) FROM PUBLIC;

-- 20261109000011_stock_import.sql / SHA256 59c4c4dfa6e193170821024de27b73acc7094b53dbf2b5b860ae8e4566bf202a
CREATE FUNCTION public.ganpro_stock_import(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE item jsonb; a public.animals; aid text; bid text; nuevos int:=0; pesadas int:=0; ts bigint; BEGIN
 IF jsonb_typeof(d->'filas')<>'array' OR jsonb_array_length(d->'filas')>2000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(d->'filas') x WHERE nullif(x->>'caravana','') IS NOT NULL GROUP BY upper(trim(x->>'caravana')) HAVING count(*)>1)
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(d->'filas') x WHERE nullif(x->>'rfid','') IS NOT NULL GROUP BY trim(x->>'rfid') HAVING count(*)>1) THEN RAISE EXCEPTION 'GANPRO_DUPLICATE_TAG'; END IF;
 FOR item IN SELECT value FROM jsonb_array_elements(d->'filas') LOOP
  aid=NULL; bid=NULL;
  SELECT id INTO aid FROM public.animals WHERE rfid=nullif(item->>'rfid','');
  SELECT id INTO bid FROM public.animals WHERE upper(trim(id_caravana))=upper(trim(item->>'caravana'));
  IF aid IS NOT NULL AND bid IS NOT NULL AND aid<>bid THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
  aid=coalesce(aid,bid); ts=coalesce((item->>'fecha')::bigint,public.ganpro_now_ms());
  IF ts>public.ganpro_now_ms()+86400000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
  IF aid IS NULL THEN
   aid=gen_random_uuid()::text;
   INSERT INTO public.animals(id,id_caravana,rfid,sexo,categoria,raza,peso_actual,lote_id,potrero_id)
   VALUES(aid,coalesce(nullif(item->>'caravana',''),'RFID-'||(item->>'rfid')),nullif(item->>'rfid',''),
    coalesce(item->>'sexo',d->>'sexo'),coalesce(item->>'categoria',d->>'categoria'),item->>'raza',(item->>'peso')::float8,d->>'lote_id',d->>'potrero_id');
   nuevos=nuevos+1;
  ELSE
   SELECT * INTO a FROM public.animals WHERE id=aid;
   IF a.estado<>'ACTIVO' THEN RAISE EXCEPTION 'GANPRO_INACTIVE_ANIMAL'; END IF;
   IF EXISTS(SELECT 1 FROM public.eventos WHERE animal_id=aid AND tipo='PESAJE' AND timestamp>ts) THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
   IF item->>'peso' IS NOT NULL THEN UPDATE public.animals SET peso_actual=(item->>'peso')::float8 WHERE id=aid; END IF;
  END IF;
  IF item->>'peso' IS NOT NULL THEN
   INSERT INTO public.eventos(animal_id,tipo,valor,timestamp) VALUES(aid,'PESAJE',(item->>'peso')::float8,ts); pesadas=pesadas+1;
  END IF;
 END LOOP;
 RETURN jsonb_build_object('message',nuevos||' animales nuevos, '||pesadas||' pesadas registradas');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_stock_import(jsonb) FROM PUBLIC;

-- 20261109000012_finance_helpers.sql / SHA256 f554ff990811a1d4d07af6b65d36c50fb5324bbc29dc1c3f0654f1847abf6387
CREATE FUNCTION public.ganpro_money(v text) RETURNS numeric LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
 IF v IS NULL OR v !~ '^\d{1,12}(\.\d{1,2})?$' OR v::numeric<=0 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 RETURN v::numeric(16,2);
END $$;
CREATE OR REPLACE FUNCTION public.ganpro_assert_open(p_date bigint) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
 IF p_date IS NULL OR p_date<=0 OR (to_timestamp(p_date/1000.0) AT TIME ZONE 'America/Argentina/Buenos_Aires')::date>
 (clock_timestamp() AT TIME ZONE 'America/Argentina/Buenos_Aires')::date THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF EXISTS(SELECT 1 FROM public.cierres_caja WHERE hasta>=p_date) THEN RAISE EXCEPTION 'GANPRO_CLOSED_PERIOD'; END IF;
END $$;
CREATE FUNCTION public.ganpro_paid(p_id text,p_until bigint DEFAULT 9223372036854775807) RETURNS numeric LANGUAGE sql STABLE AS $$
 SELECT coalesce((SELECT saldo_previo_conciliado FROM public.movimientos_financieros WHERE id=p_id AND coalesce(adopcion_fecha,fecha)<p_until),0)+abs(coalesce((SELECT sum(monto) FROM public.asientos_caja WHERE movimiento_id=p_id AND fecha<p_until),0))
$$;
CREATE FUNCTION public.ganpro_finance_settle(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE doc public.movimientos_financieros; account public.cuentas_caja; amount numeric:=public.ganpro_money(d->>'monto'); ts bigint:=(d->>'fecha')::bigint; ident text; BEGIN
 PERFORM public.ganpro_assert_open(ts);
 SELECT * INTO doc FROM public.movimientos_financieros WHERE id=d->>'movimiento_id' AND ledger_version=1 AND anulado_en IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 IF ts<coalesce(doc.adopcion_fecha,doc.fecha) OR EXISTS(SELECT 1 FROM public.asientos_caja WHERE movimiento_id=doc.id AND fecha>ts) THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
 SELECT * INTO account FROM public.cuentas_caja WHERE id=d->>'cuenta_id';
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 IF ts<account.fecha_apertura THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
 IF amount>round(doc.monto::numeric,2)-public.ganpro_paid(doc.id) THEN RAISE EXCEPTION 'GANPRO_INSUFFICIENT_BALANCE'; END IF;
 INSERT INTO public.asientos_caja(cuenta_id,movimiento_id,monto,fecha,actor_id)
 VALUES(account.id,doc.id,CASE WHEN doc.tipo='INGRESO' THEN amount ELSE -amount END,ts,auth.uid()) RETURNING id INTO ident;
 UPDATE public.movimientos_financieros SET cobrado=public.ganpro_paid(doc.id)>=round(doc.monto::numeric,2),fecha_cobro=ts WHERE id=doc.id;
 RETURN jsonb_build_object('id',ident,'message','Cobro / pago registrado');
END $$;
CREATE FUNCTION public.ganpro_finance_document(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE ident text; ts bigint:=(d->>'fecha')::bigint; amount numeric:=public.ganpro_money(d->>'monto'); BEGIN
 PERFORM public.ganpro_assert_open(ts);
 IF d->>'tipo' NOT IN('GASTO','INGRESO') OR nullif(trim(d->>'categoria'),'') IS NULL OR nullif(trim(d->>'contraparte'),'') IS NULL THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF coalesce((d->>'vencimiento')::bigint,ts)<ts THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
 IF d->>'categoria' IN('VENTA','COMPRA') AND current_setting('ganpro.command',true)<>'stock.movement' THEN RAISE EXCEPTION 'GANPRO_PLAN_REQUIRES_STOCK'; END IF;
 IF d->>'lote_id' IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.lotes WHERE id=d->>'lote_id') THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 INSERT INTO public.movimientos_financieros(tipo,categoria,lote_id,monto,fecha,descripcion,comprobante,dte_numero,cabezas,kg,categoria_animal,renspa_destino,dte_estado,cobrado,ledger_version,vencimiento,contraparte,centro_costo,animal_ids)
 VALUES(d->>'tipo',d->>'categoria',d->>'lote_id',amount,ts,d->>'descripcion',d->>'comprobante',d->>'dte_numero',(d->>'cabezas')::int,(d->>'kg')::float8,d->>'categoria_animal',d->>'renspa_destino',CASE WHEN d->>'dte_numero' IS NOT NULL THEN 'EMITIDO' END,false,1,
 coalesce((d->>'vencimiento')::bigint,ts),d->>'contraparte',d->>'centro_costo',ARRAY(SELECT jsonb_array_elements_text(coalesce(d->'animal_ids','[]')))) RETURNING id INTO ident;
 IF d->>'pagado' IS NOT NULL THEN
  PERFORM public.ganpro_finance_settle(jsonb_build_object('movimiento_id',ident,'cuenta_id',d->>'cuenta_id','monto',d->>'pagado','fecha',ts));
 END IF;
 RETURN jsonb_build_object('id',ident,'message','Comprobante registrado');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_money(text),public.ganpro_paid(text,bigint),public.ganpro_finance_settle(jsonb),public.ganpro_finance_document(jsonb) FROM PUBLIC;

-- 20261109000013_cash_operations.sql / SHA256 fb0a395f1ee2ecc60506a2fe8d894b226c150dd7167f0707dae30ad19c5c73e9
CREATE FUNCTION public.ganpro_cash_account(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE ident text; ts bigint:=(d->>'fecha')::bigint; BEGIN
 PERFORM public.ganpro_assert_open(ts);
 IF nullif(trim(d->>'nombre'),'') IS NULL OR d->>'saldo_inicial' !~ '^-?\d{1,12}(\.\d{1,2})?$' THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 INSERT INTO public.cuentas_caja(nombre,saldo_inicial,fecha_apertura) VALUES(trim(d->>'nombre'),(d->>'saldo_inicial')::numeric,ts) RETURNING id INTO ident;
 RETURN jsonb_build_object('id',ident,'message','Cuenta abierta');
END $$;
CREATE FUNCTION public.ganpro_cash_transfer(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE ident uuid:=gen_random_uuid(); ts bigint:=(d->>'fecha')::bigint; amount numeric:=public.ganpro_money(d->>'monto'); BEGIN
 PERFORM public.ganpro_assert_open(ts);
 IF d->>'origen_id'=d->>'destino_id' OR (SELECT count(*) FROM public.cuentas_caja WHERE id IN(d->>'origen_id',d->>'destino_id'))<>2 THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 IF EXISTS(SELECT 1 FROM public.cuentas_caja WHERE id IN(d->>'origen_id',d->>'destino_id') AND fecha_apertura>ts) THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
 INSERT INTO public.asientos_caja(cuenta_id,transferencia_id,monto,fecha,actor_id) VALUES
 (d->>'origen_id',ident,-amount,ts,auth.uid()),(d->>'destino_id',ident,amount,ts,auth.uid());
 RETURN jsonb_build_object('id',ident,'message','Transferencia registrada');
END $$;
CREATE FUNCTION public.ganpro_cash_reverse(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE original public.asientos_caja; ident text; ts bigint:=(d->>'fecha')::bigint; BEGIN
 PERFORM public.ganpro_assert_open(ts);
 SELECT * INTO original FROM public.asientos_caja WHERE id=d->>'id';
 IF NOT FOUND OR original.reversa_de IS NOT NULL OR original.transferencia_id IS NOT NULL THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 PERFORM public.ganpro_assert_open(original.fecha);
 IF ts<original.fecha OR EXISTS(SELECT 1 FROM public.asientos_caja WHERE movimiento_id=original.movimiento_id AND fecha>ts) THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
 IF EXISTS(SELECT 1 FROM public.asientos_caja WHERE reversa_de=original.id) THEN RAISE EXCEPTION 'GANPRO_ALREADY_REVERSED'; END IF;
 IF nullif(trim(d->>'motivo'),'') IS NULL THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 INSERT INTO public.asientos_caja(cuenta_id,movimiento_id,reversa_de,monto,fecha,motivo,actor_id)
 VALUES(original.cuenta_id,original.movimiento_id,original.id,-original.monto,ts,d->>'motivo',auth.uid()) RETURNING id INTO ident;
 UPDATE public.movimientos_financieros SET cobrado=false WHERE id=original.movimiento_id;
 RETURN jsonb_build_object('id',ident,'message','Cobro / pago revertido');
END $$;
CREATE FUNCTION public.ganpro_cash_close(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE ts bigint:=(d->>'fecha')::bigint; last_ms bigint; BEGIN
 PERFORM public.ganpro_assert_open(ts);
 IF (to_timestamp(ts/1000.0) AT TIME ZONE 'America/Argentina/Buenos_Aires')::date>=(clock_timestamp() AT TIME ZONE 'America/Argentina/Buenos_Aires')::date THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
 last_ms=extract(epoch FROM (((to_timestamp(ts/1000.0) AT TIME ZONE 'America/Argentina/Buenos_Aires')::date+1)::timestamp AT TIME ZONE 'America/Argentina/Buenos_Aires'))*1000-1;
 INSERT INTO public.cierres_caja(hasta,actor_id) VALUES(last_ms,auth.uid());
 RETURN jsonb_build_object('message','Período cerrado');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_cash_account(jsonb),public.ganpro_cash_transfer(jsonb),public.ganpro_cash_reverse(jsonb),public.ganpro_cash_close(jsonb) FROM PUBLIC;

-- 20261109000014_stock_movement.sql / SHA256 80cf10ccc528a54016c85fc4f1ff81ed849538a1751eaca121adf1cea92fb284
CREATE FUNCTION public.ganpro_stock_movement(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE kind text:=d->>'tipo'; ts bigint:=(d->>'fecha')::bigint; tag text; tags text[];
 a public.animals; ids text[]:='{}'; cat text; sex text; amount jsonb; plan public.escenario_lineas; BEGIN
 PERFORM public.ganpro_assert_open(ts);
 IF kind IS NULL OR kind NOT IN('VENTA','COMPRA','MUERTE','NACIMIENTO','TRASLADO') THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 SELECT array_agg(upper(trim(value))) INTO tags FROM jsonb_array_elements_text(d->'caravanas');
 IF coalesce(cardinality(tags),0)=0 OR cardinality(tags)>1000 OR EXISTS(SELECT 1 FROM unnest(tags) x GROUP BY x HAVING count(*)>1) THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF d->>'lote_destino_id' IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.lotes WHERE id=d->>'lote_destino_id')
 OR d->>'potrero_destino_id' IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.potreros WHERE id=d->>'potrero_destino_id') THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 IF kind IN('VENTA','COMPRA') THEN PERFORM public.ganpro_money(d->>'monto'); END IF;
 IF kind='VENTA' AND (d->>'kg' IS NULL OR (d->>'kg')::numeric<=0) THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF d->>'escenario_linea_id' IS NOT NULL THEN
  SELECT * INTO plan FROM public.escenario_lineas WHERE id=d->>'escenario_linea_id';
  IF NOT FOUND OR plan.movimiento_id IS NOT NULL OR plan.tipo<>kind OR plan.cabezas<>cardinality(tags) THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 END IF;
 FOREACH tag IN ARRAY tags LOOP
  IF kind IN('COMPRA','NACIMIENTO') THEN
   sex=coalesce(d->>'sexo','H'); cat=coalesce(d->>'categoria',CASE WHEN sex='M' THEN 'Ternero' ELSE 'Ternera' END);
   IF kind='NACIMIENTO' AND cat NOT IN('Ternero','Ternera') THEN RAISE EXCEPTION 'GANPRO_SEX_CATEGORY'; END IF;
   INSERT INTO public.animals(id_caravana,sexo,categoria,estado,fecha_nacimiento,peso_actual,lote_id,potrero_id)
   VALUES(tag,sex,cat,'ACTIVO',CASE WHEN kind='NACIMIENTO' THEN ts END,
   (d->>'kg')::float8/cardinality(tags),d->>'lote_destino_id',d->>'potrero_destino_id') RETURNING * INTO a;
   INSERT INTO public.eventos(animal_id,tipo,timestamp,notas,dte_numero) VALUES(a.id,kind,ts,d->>'notas',d->>'dte_numero');
   IF a.peso_actual IS NOT NULL THEN INSERT INTO public.eventos(animal_id,tipo,valor,timestamp) VALUES(a.id,'PESAJE',a.peso_actual,ts); END IF;
  ELSE
   SELECT * INTO a FROM public.animals WHERE upper(trim(id_caravana))=tag;
   IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
   IF a.estado<>'ACTIVO' THEN RAISE EXCEPTION 'GANPRO_INACTIVE_ANIMAL'; END IF;
   IF a.fecha_nacimiento>ts OR EXISTS(SELECT 1 FROM public.eventos WHERE animal_id=a.id AND timestamp>ts) OR EXISTS(SELECT 1 FROM public.animal_movements WHERE animal_id=a.id AND fecha>ts) THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
   IF kind='TRASLADO' THEN
    IF d->>'lote_destino_id' IS NULL AND d->>'potrero_destino_id' IS NULL THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
    INSERT INTO public.animal_movements(animal_id,potrero_origen_id,potrero_destino_id,lote_origen_id,lote_destino_id,fecha)
    VALUES(a.id,a.potrero_id,coalesce(d->>'potrero_destino_id',a.potrero_id),a.lote_id,coalesce(d->>'lote_destino_id',a.lote_id),ts);
    UPDATE public.animals SET potrero_id=coalesce(d->>'potrero_destino_id',potrero_id),lote_id=coalesce(d->>'lote_destino_id',lote_id) WHERE id=a.id;
   ELSE
    IF kind='VENTA' AND EXISTS(SELECT 1 FROM public.operation_logs WHERE fecha_aplicacion<=ts AND fecha_fin_carencia>ts AND (animal_id=a.id OR (lote_id IS NOT NULL AND lote_id=a.lote_id))) THEN RAISE EXCEPTION 'GANPRO_WITHDRAWAL'; END IF;
    UPDATE public.animals SET estado=CASE WHEN kind='VENTA' THEN 'VENDIDO' ELSE 'MUERTO' END WHERE id=a.id;
    INSERT INTO public.eventos(animal_id,tipo,timestamp,notas,dte_numero) VALUES(a.id,kind,ts,d->>'notas',d->>'dte_numero');
   END IF;
  END IF;
  ids=array_append(ids,a.id);
 END LOOP;
 IF kind IN('VENTA','COMPRA') THEN
  amount=public.ganpro_finance_document(d||jsonb_build_object('tipo',CASE WHEN kind='VENTA' THEN 'INGRESO' ELSE 'GASTO' END,'categoria',kind,
   'descripcion',coalesce(d->>'notas',kind||' '||cardinality(tags)||' cabezas'),'cabezas',cardinality(tags),'animal_ids',to_jsonb(ids),
   'categoria_animal',(SELECT CASE WHEN count(DISTINCT categoria)=1 THEN min(categoria) END FROM public.animals WHERE id=ANY(ids)),
   'lote_id',(SELECT CASE WHEN count(DISTINCT lote_id)=1 THEN min(lote_id) END FROM public.animals WHERE id=ANY(ids))));
  IF kind='VENTA' THEN UPDATE public.animals SET venta_movimiento_id=amount->>'id' WHERE id=ANY(ids);
  ELSE UPDATE public.animals SET compra_movimiento_id=amount->>'id' WHERE id=ANY(ids); END IF;
  IF plan.id IS NOT NULL THEN UPDATE public.escenario_lineas SET movimiento_id=amount->>'id' WHERE id=plan.id; END IF;
 END IF;
 RETURN jsonb_build_object('message',kind||': '||cardinality(tags)||' animales registrados','id',amount->>'id');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_stock_movement(jsonb) FROM PUBLIC;

-- 20261109000015_finance_void.sql / SHA256 7345e6353c1b0c5be6f0cef88c371d0cdd9dde0b00869cb4183ed376cbd4e0e1
CREATE FUNCTION public.ganpro_finance_void(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE doc public.movimientos_financieros; a public.animals; ident text; ts bigint:=(d->>'fecha')::bigint; BEGIN
 PERFORM public.ganpro_assert_open(ts);
 SELECT * INTO doc FROM public.movimientos_financieros WHERE id=d->>'id' AND ledger_version=1 AND anulado_en IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 PERFORM public.ganpro_assert_open(coalesce(doc.adopcion_fecha,doc.fecha));
 IF doc.categoria IN('VENTA','COMPRA') AND coalesce(cardinality(doc.animal_ids),0)=0 THEN RAISE EXCEPTION 'GANPRO_REVERSAL_REQUIRED'; END IF;
 IF ts<coalesce(doc.adopcion_fecha,doc.fecha) OR EXISTS(SELECT 1 FROM public.asientos_caja WHERE movimiento_id=doc.id AND fecha>ts) THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
 IF public.ganpro_paid(doc.id)<>0 OR nullif(trim(d->>'motivo'),'') IS NULL THEN RAISE EXCEPTION 'GANPRO_REVERSAL_REQUIRED'; END IF;
 FOREACH ident IN ARRAY coalesce(doc.animal_ids,'{}') LOOP
  SELECT * INTO a FROM public.animals WHERE id=ident;
  IF NOT FOUND OR (doc.categoria='VENTA' AND (a.estado<>'VENDIDO' OR a.venta_movimiento_id IS DISTINCT FROM doc.id)) OR (doc.categoria='COMPRA' AND (a.estado<>'ACTIVO' OR a.compra_movimiento_id IS DISTINCT FROM doc.id)) THEN RAISE EXCEPTION 'GANPRO_REVERSAL_REQUIRED'; END IF;
  IF doc.categoria='COMPRA' THEN
   -- Retain identity and history: an annulled purchase is an exit, not a DELETE.
   UPDATE public.animals SET estado='DESCARTE',compra_movimiento_id=NULL WHERE id=a.id;
  ELSE UPDATE public.animals SET estado='ACTIVO',venta_movimiento_id=NULL WHERE id=a.id; END IF;
  INSERT INTO public.eventos(animal_id,tipo,timestamp,valor,notas) VALUES(a.id,'ANULACION',ts,CASE WHEN doc.categoria='VENTA' THEN 1 ELSE -1 END,'Reversión de comprobante '||doc.id||': '||(d->>'motivo'));
 END LOOP;
 UPDATE public.movimientos_financieros SET anulado_en=ts WHERE id=doc.id;
 UPDATE public.escenario_lineas SET movimiento_id=NULL WHERE movimiento_id=doc.id;
 RETURN jsonb_build_object('message','Comprobante anulado con historial');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_finance_void(jsonb) FROM PUBLIC;

-- 20261109000016_managed_guards.sql / SHA256 068db67bff8c6103c4d8e00de0fa4c0fdbceff8dbfe9dc7befb992f596f8f173
CREATE FUNCTION public.ganpro_guard_managed_document() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE cmd text:=coalesce(current_setting('ganpro.command',true),''); BEGIN
 IF TG_OP='INSERT' THEN
  IF NEW.ledger_version=1 AND cmd NOT IN('stock.movement','finance.document') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
  RETURN NEW;
 END IF;
 IF TG_OP='UPDATE' AND OLD.ledger_version=0 AND NEW.ledger_version=1 AND cmd<>'finance.adopt' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF OLD.ledger_version=1 THEN
  IF TG_OP='DELETE' THEN RAISE EXCEPTION 'GANPRO_REVERSAL_REQUIRED'; END IF;
  IF cmd NOT IN('finance.settle','finance.reverse','finance.void','stock.movement','finance.document') AND
   (to_jsonb(NEW)-ARRAY['server_updated_at','updated_at','dte_estado']) IS DISTINCT FROM (to_jsonb(OLD)-ARRAY['server_updated_at','updated_at','dte_estado']) THEN
   RAISE EXCEPTION 'GANPRO_CONFLICT' USING ERRCODE='40001';
  END IF;
  IF NEW.ledger_version<>OLD.ledger_version THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 END IF;
 RETURN coalesce(NEW,OLD);
END $$;
CREATE TRIGGER ganpro_managed_document BEFORE INSERT OR UPDATE OR DELETE ON public.movimientos_financieros FOR EACH ROW EXECUTE FUNCTION public.ganpro_guard_managed_document();
CREATE FUNCTION public.ganpro_guard_document_links() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF (TG_OP='INSERT' AND (NEW.venta_movimiento_id IS NOT NULL OR NEW.compra_movimiento_id IS NOT NULL)) OR
 (TG_OP='UPDATE' AND (NEW.venta_movimiento_id IS DISTINCT FROM OLD.venta_movimiento_id OR NEW.compra_movimiento_id IS DISTINCT FROM OLD.compra_movimiento_id)) THEN
  IF coalesce(current_setting('ganpro.command',true),'') NOT IN('stock.movement','finance.void') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER ganpro_document_links BEFORE INSERT OR UPDATE ON public.animals FOR EACH ROW EXECUTE FUNCTION public.ganpro_guard_document_links();
REVOKE ALL ON FUNCTION public.ganpro_guard_managed_document(),public.ganpro_guard_document_links() FROM PUBLIC;

-- 20261109000017_polygon_measure.sql / SHA256 ab711b07c98a49b727a7808e2c173d455eb0b9682fa0324afae118ad2c699eb6
CREATE FUNCTION public.ganpro_segments_intersect(ax float8,ay float8,bx float8,by_ float8,cx float8,cy float8,dx float8,dy float8)
RETURNS boolean LANGUAGE sql IMMUTABLE AS $$
 SELECT greatest(least(ax,bx),least(cx,dx))<=least(greatest(ax,bx),greatest(cx,dx))+1e-12
 AND greatest(least(ay,by_),least(cy,dy))<=least(greatest(ay,by_),greatest(cy,dy))+1e-12
 AND ((bx-ax)*(cy-ay)-(by_-ay)*(cx-ax))*((bx-ax)*(dy-ay)-(by_-ay)*(dx-ax))<=1e-24
 AND ((dx-cx)*(ay-cy)-(dy-cy)*(ax-cx))*((dx-cx)*(by_-cy)-(dy-cy)*(bx-cx))<=1e-24
$$;
CREATE FUNCTION public.ganpro_measure_polygon(g jsonb) RETURNS jsonb LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE ring jsonb; n int; i int; j int; a jsonb; b jsonb; c jsonb; d jsonb;
 x float8; y float8; x2 float8; y2 float8; area float8:=0; perimeter float8:=0; h float8; minx float8:=180; maxx float8:=-180;
BEGIN
 IF g->>'type'<>'Polygon' OR jsonb_typeof(g->'coordinates')<>'array' OR jsonb_array_length(g->'coordinates')<>1 THEN RAISE EXCEPTION 'GANPRO_INVALID_GEOMETRY'; END IF;
 ring=g->'coordinates'->0; n=jsonb_array_length(ring);
 IF n<4 OR n>501 OR ring->0<>ring->(n-1) THEN RAISE EXCEPTION 'GANPRO_INVALID_GEOMETRY'; END IF;
 FOR i IN 0..n-2 LOOP
  a=ring->i; b=ring->(i+1);
  IF jsonb_typeof(a)<>'array' OR jsonb_array_length(a)<>2 OR jsonb_typeof(a->0)<>'number' OR jsonb_typeof(a->1)<>'number' THEN RAISE EXCEPTION 'GANPRO_INVALID_GEOMETRY'; END IF;
  x=(a->>0)::float8; y=(a->>1)::float8; x2=(b->>0)::float8; y2=(b->>1)::float8;
  IF x NOT BETWEEN -180 AND 180 OR y NOT BETWEEN -85 AND 85 THEN RAISE EXCEPTION 'GANPRO_INVALID_GEOMETRY'; END IF;
  minx=least(minx,x); maxx=greatest(maxx,x);
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(ring) WITH ORDINALITY q(point,idx) WHERE idx>i+1 AND idx<n AND point=a) THEN RAISE EXCEPTION 'GANPRO_INVALID_GEOMETRY'; END IF;
  area=area+radians(x2-x)*(2+sin(radians(y))+sin(radians(y2)));
  h=power(sin(radians(y2-y)/2),2)+cos(radians(y))*cos(radians(y2))*power(sin(radians(x2-x)/2),2);
  perimeter=perimeter+2*6371008.8*asin(least(1,sqrt(h)));
  IF i<n-3 THEN
   FOR j IN i+2..n-2 LOOP
    IF i=0 AND j=n-2 THEN CONTINUE; END IF;
    c=ring->j; d=ring->(j+1);
    IF public.ganpro_segments_intersect(x,y,x2,y2,(c->>0)::float8,(c->>1)::float8,(d->>0)::float8,(d->>1)::float8) THEN RAISE EXCEPTION 'GANPRO_INVALID_GEOMETRY'; END IF;
   END LOOP;
  END IF;
 END LOOP;
 area=abs(area*6371008.8*6371008.8/2)/10000;
 IF maxx-minx>180 OR area<0.01 OR area>1000000 THEN RAISE EXCEPTION 'GANPRO_INVALID_GEOMETRY'; END IF;
 RETURN jsonb_build_object('hectareas',round(area::numeric,2),'perimetro_m',round(perimeter::numeric,2));
END $$;
REVOKE ALL ON FUNCTION public.ganpro_segments_intersect(float8,float8,float8,float8,float8,float8,float8,float8),public.ganpro_measure_polygon(jsonb) FROM PUBLIC;

-- 20261109000018_map.sql / SHA256 e93b5461ee7141962f22adb87020d2cc7d16e0ae03e64b0bbbb2409e873316c9
CREATE FUNCTION public.ganpro_map_save(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE ident text:=coalesce(d->>'id',gen_random_uuid()::text); p public.potreros; measured jsonb; BEGIN
 SELECT * INTO p FROM public.potreros WHERE id=ident;
 IF FOUND AND ((d->>'expected_version')::int IS DISTINCT FROM p.map_version) THEN RAISE EXCEPTION 'GANPRO_MAP_CONFLICT'; END IF;
 IF NOT FOUND AND d ? 'id' THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 IF nullif(trim(d->>'nombre'),'') IS NULL THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 measured=public.ganpro_measure_polygon(d->'geometry');
 IF p.id IS NULL THEN INSERT INTO public.potreros(id,nombre) VALUES(ident,d->>'nombre'); END IF;
 UPDATE public.potreros SET nombre=d->>'nombre',geo_json=(d->'geometry')::text,
 hectareas=(measured->>'hectareas')::float8,perimetro_m=(measured->>'perimetro_m')::numeric,
 tipo_potrero=coalesce(d->>'tipo_potrero','CAMPO_NATURAL'),recurso_forrajero=d->>'recurso_forrajero',
 capacidad_ev=(d->>'capacidad_ev')::float8,capacidad_cabezas=(d->>'capacidad_cabezas')::int,
 estado_forraje=coalesce(d->>'estado_forraje','REGULAR'),agua=(d->>'agua')::boolean,
 sombra=(d->>'sombra')::boolean,notas=d->>'notas',map_version=map_version+1 WHERE id=ident;
 RETURN measured||jsonb_build_object('id',ident,'message','Potrero guardado');
END $$;
CREATE FUNCTION public.ganpro_protect_map() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE measured jsonb; shape jsonb; BEGIN
 IF NEW.geo_json IS NOT NULL AND (TG_OP='INSERT' OR NEW.geo_json IS DISTINCT FROM OLD.geo_json OR NEW.hectareas IS DISTINCT FROM OLD.hectareas) THEN
  shape=NEW.geo_json::jsonb;
  IF shape->>'type'='Feature' THEN shape=shape->'geometry'; END IF;
  IF shape->>'type'='FeatureCollection' AND jsonb_array_length(shape->'features')=1 THEN shape=shape->'features'->0->'geometry'; END IF;
  measured=public.ganpro_measure_polygon(shape);
  NEW.hectareas=(measured->>'hectareas')::float8;NEW.perimetro_m=(measured->>'perimetro_m')::numeric;
 END IF;
 IF TG_OP='UPDATE' AND current_setting('ganpro.command',true) IS DISTINCT FROM 'map.save' AND to_jsonb(NEW)-ARRAY['updated_at','server_updated_at','server_created_at','map_version'] IS DISTINCT FROM to_jsonb(OLD)-ARRAY['updated_at','server_updated_at','server_created_at','map_version'] THEN NEW.map_version=OLD.map_version+1; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER ganpro_protect_map BEFORE INSERT OR UPDATE ON public.potreros FOR EACH ROW EXECUTE FUNCTION public.ganpro_protect_map();
REVOKE ALL ON FUNCTION public.ganpro_map_save(jsonb),public.ganpro_protect_map() FROM PUBLIC;

-- 20261109000019_dispatcher.sql / SHA256 0caf0a5aabd1194c4a4fe3eaca3dcf3c48fde29004c448bc6580a17fc6d48263
CREATE FUNCTION public.ganpro_command(p_name text,p_key uuid,p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE cached public.command_receipts; result jsonb; fingerprint text; BEGIN
 PERFORM public.ganpro_lock();
 IF auth.uid() IS NULL OR coalesce(public.ganpro_rol(),'') NOT IN('admin','campo') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF p_key IS NULL OR p_data IS NULL OR octet_length(p_data::text)>4000000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 fingerprint=encode(sha256(convert_to(p_name||':'||p_data::text,'UTF8')),'hex');
 SELECT * INTO cached FROM public.command_receipts WHERE id=p_key;
 IF FOUND THEN
  IF cached.actor_id<>auth.uid() OR cached.command<>p_name OR cached.fingerprint<>fingerprint THEN RAISE EXCEPTION 'GANPRO_IDEMPOTENCY_CONFLICT'; END IF;
  RETURN cached.result;
 END IF;
 PERFORM set_config('ganpro.command',p_name,true);PERFORM set_config('ganpro.command_key',p_key::text,true);
 CASE p_name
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
 WHEN 'health.apply' THEN result=public.ganpro_health_apply(p_data);
 WHEN 'batch' THEN result=public.ganpro_apply_batch(p_data);
 ELSE RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END CASE;
 INSERT INTO public.command_receipts(id,actor_id,command,fingerprint,result) VALUES(p_key,auth.uid(),p_name,fingerprint,result);
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_command(text,uuid,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ganpro_command(text,uuid,jsonb) TO authenticated;

-- 20261109000020_sync_clock.sql / SHA256 e51f4e7b933069b06bf6fc7dfddec5617866eb15c03acc74a91f26b829c20e25
CREATE TABLE public.sync_clock(id int PRIMARY KEY CHECK(id=1),last_ms bigint NOT NULL);
INSERT INTO public.sync_clock VALUES(1,0);
ALTER TABLE public.sync_clock ENABLE ROW LEVEL SECURITY;
CREATE FUNCTION public.ganpro_next_sync_ms() RETURNS bigint LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE tick bigint; BEGIN
 PERFORM public.ganpro_lock();
 UPDATE public.sync_clock SET last_ms=greatest(public.ganpro_now_ms(),last_ms+1) WHERE id=1 RETURNING last_ms INTO tick;
 RETURN tick;
END $$;
CREATE OR REPLACE FUNCTION public.ganpro_sync_stamp() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE tick bigint:=public.ganpro_next_sync_ms(); BEGIN
 IF TG_OP='INSERT' THEN
  NEW.server_created_at=tick;NEW.created_at=coalesce(NEW.created_at,tick);NEW.updated_at=coalesce(NEW.updated_at,tick);
  DELETE FROM public.sync_tombstones WHERE table_name=TG_TABLE_NAME AND record_id=NEW.id;
 ELSE NEW.server_created_at=OLD.server_created_at;
  IF NEW.updated_at IS NOT DISTINCT FROM OLD.updated_at THEN NEW.updated_at=public.ganpro_now_ms(); END IF;
 END IF;
 NEW.server_updated_at=tick;RETURN NEW;
END $$;
CREATE OR REPLACE FUNCTION public.ganpro_sync_tombstone() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
BEGIN
 INSERT INTO public.sync_tombstones(table_name,record_id,deleted_at) VALUES(TG_TABLE_NAME,OLD.id,public.ganpro_next_sync_ms())
 ON CONFLICT(table_name,record_id) DO UPDATE SET deleted_at=EXCLUDED.deleted_at;RETURN OLD;
END $$;
DO $$ DECLARE t text; maximum bigint; BEGIN
 FOREACH t IN ARRAY public.ganpro_sync_tables()||ARRAY['servicios','revisacion_toros','racion_ingredientes','sigsa_stock','escenarios','escenario_lineas'] LOOP
  IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid=('public.'||t)::regclass AND tgname='ganpro_lock_write') THEN
   EXECUTE format('CREATE TRIGGER ganpro_lock_write BEFORE INSERT OR UPDATE OR DELETE ON public.%I FOR EACH STATEMENT EXECUTE FUNCTION public.ganpro_lock_statement()',t);
  END IF;
  EXECUTE format('SELECT coalesce(max(server_updated_at),0) FROM public.%I',t) INTO maximum;
  UPDATE public.sync_clock SET last_ms=greatest(last_ms,maximum) WHERE id=1;
 END LOOP;
 SELECT coalesce(max(deleted_at),0) INTO maximum FROM public.sync_tombstones;
 UPDATE public.sync_clock SET last_ms=greatest(last_ms,maximum) WHERE id=1;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_next_sync_ms() FROM PUBLIC;

-- 20261109000021_sync_guard.sql / SHA256 4984618cd1c9b47d55c015203e00e7137f8910b6d70a8bd3a846fb29f61f1e79
CREATE TABLE public.sync_push_receipts(fingerprint text PRIMARY KEY,created_at timestamptz NOT NULL DEFAULT now());
ALTER TABLE public.sync_push_receipts ENABLE ROW LEVEL SECURITY;
ALTER FUNCTION public.ganpro_sync_push(jsonb,bigint) RENAME TO ganpro_sync_push_v3;
ALTER FUNCTION public.ganpro_sync_pull(bigint) RENAME TO ganpro_sync_pull_v3;
REVOKE ALL ON FUNCTION public.ganpro_sync_push_v3(jsonb,bigint),public.ganpro_sync_pull_v3(bigint) FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION public.ganpro_sync_pull(p_last_pulled_at bigint) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE result jsonb; tick bigint; BEGIN
 PERFORM public.ganpro_lock();
 result=public.ganpro_sync_pull_v3(p_last_pulled_at);
 tick=public.ganpro_next_sync_ms();
 RETURN result||jsonb_build_object('timestamp',tick);
END $$;
CREATE FUNCTION public.ganpro_sync_push(p_changes jsonb,p_last_pulled_at bigint) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE t text; group_ jsonb; changes jsonb:='{}'; row_ jsonb; list_ jsonb; kind text;
 conflict boolean; v_fingerprint text:=encode(sha256(convert_to(p_changes::text||':'||p_last_pulled_at::text,'UTF8')),'hex'); BEGIN
 PERFORM public.ganpro_lock();
 IF jsonb_typeof(p_changes)<>'object' OR p_last_pulled_at<0 OR octet_length(p_changes::text)>4000000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF EXISTS(SELECT 1 FROM public.sync_push_receipts WHERE sync_push_receipts.fingerprint=v_fingerprint) THEN RETURN; END IF;
 PERFORM set_config('ganpro.command','sync',true);
 FOR t,group_ IN SELECT key,value FROM jsonb_each(p_changes) LOOP
  IF t<>ALL(public.ganpro_sync_tables()) THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
  FOREACH kind IN ARRAY ARRAY['created','updated','deleted'] LOOP
   list_=coalesce(group_->kind,'[]');
   IF jsonb_typeof(list_)<>'array' OR jsonb_array_length(list_)>10000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
   IF kind='deleted' THEN
    EXECUTE format('SELECT EXISTS(SELECT 1 FROM public.%I WHERE id IN(SELECT jsonb_array_elements_text($1)) AND server_updated_at>$2)',t) INTO conflict USING list_,p_last_pulled_at;
   ELSE
    EXECUTE format('SELECT EXISTS(SELECT 1 FROM public.%I x JOIN jsonb_array_elements($1) e ON x.id=e->>''id'' WHERE $3 OR x.server_updated_at>$2)',t) INTO conflict USING list_,p_last_pulled_at,kind='created';
   END IF;
   IF conflict THEN RAISE EXCEPTION 'GANPRO_CONFLICT' USING ERRCODE='40001'; END IF;
   IF kind<>'deleted' THEN
    SELECT coalesce(jsonb_agg(value-ARRAY['venta_movimiento_id','compra_movimiento_id','ledger_version','animal_ids','map_version','perimetro_m','server_updated_at','server_created_at']),'[]') INTO list_ FROM jsonb_array_elements(list_);
   END IF;
   changes=jsonb_set(changes,ARRAY[t],coalesce(changes->t,'{}')||jsonb_build_object(kind,list_));
  END LOOP;
 END LOOP;
 PERFORM public.ganpro_sync_push_v3(changes,p_last_pulled_at);
 IF p_changes<>'{}' THEN INSERT INTO public.sync_push_receipts VALUES(v_fingerprint,now()); END IF;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_sync_push(jsonb,bigint),public.ganpro_sync_pull(bigint) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.ganpro_sync_push(jsonb,bigint),public.ganpro_sync_pull(bigint) TO service_role;

-- 20261109000022_ledger_snapshot.sql / SHA256 fab0d72cfa35df8956e5bbb7c4f310ce87e00f115f4b6da2f2947112fc7a2b4c
CREATE FUNCTION public.ganpro_ledger_snapshot(p_month text) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE start_ms bigint; end_ms bigint; cutoff bigint; accounts jsonb; docs jsonb; entries jsonb; totals jsonb; legacy jsonb; BEGIN
 IF auth.uid() IS NULL OR public.ganpro_rol() IS NULL THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF p_month IS NULL OR p_month !~ '^\d{4}-(0[1-9]|1[0-2])$' THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 PERFORM public.ganpro_lock();
 start_ms=extract(epoch FROM ((p_month||'-01')::date::timestamp AT TIME ZONE 'America/Argentina/Buenos_Aires'))*1000;
 end_ms=extract(epoch FROM (((p_month||'-01')::date+interval '1 month')::timestamp AT TIME ZONE 'America/Argentina/Buenos_Aires'))*1000;
 cutoff=least(end_ms,extract(epoch FROM (((clock_timestamp() AT TIME ZONE 'America/Argentina/Buenos_Aires')::date)::timestamp AT TIME ZONE 'America/Argentina/Buenos_Aires'))*1000);
 SELECT coalesce(jsonb_agg(jsonb_build_object('id',id,'nombre',nombre,'saldo',saldo::text,'fecha_apertura',fecha_apertura) ORDER BY nombre),'[]') INTO accounts
 FROM(SELECT c.*,c.saldo_inicial+coalesce((SELECT sum(monto) FROM public.asientos_caja a WHERE a.cuenta_id=c.id AND fecha<end_ms),0) saldo FROM public.cuentas_caja c WHERE fecha_apertura<end_ms) q;
 SELECT coalesce(jsonb_agg(jsonb_build_object('id',id,'tipo',tipo,'categoria',categoria,'fecha',fecha,'vencimiento',vencimiento,'contraparte',contraparte,'descripcion',descripcion,'comprobante',comprobante,'monto',amount::text,'pagado',paid::text,'pendiente',(amount-paid)::text) ORDER BY fecha DESC,id),'[]') INTO docs
 FROM(SELECT m.*,round(m.monto::numeric,2) amount,public.ganpro_paid(m.id,end_ms) paid FROM public.movimientos_financieros m WHERE ledger_version=1 AND coalesce(adopcion_fecha,fecha)<end_ms AND (anulado_en IS NULL OR anulado_en>=end_ms)) q;
 SELECT coalesce(jsonb_agg(jsonb_build_object('id',a.id,'cuenta_id',cuenta_id,'movimiento_id',movimiento_id,'transferencia_id',transferencia_id,'reversa_de',reversa_de,'monto',a.monto::text,'fecha',a.fecha,'motivo',a.motivo) ORDER BY a.fecha DESC,a.created_at DESC),'[]') INTO entries FROM public.asientos_caja a WHERE a.fecha<end_ms;
 SELECT jsonb_build_object(
  'saldo',coalesce((SELECT sum((v->>'saldo')::numeric) FROM jsonb_array_elements(accounts) v),0)::text,
  'por_cobrar',coalesce(sum(amount-paid) FILTER(WHERE tipo='INGRESO'),0)::text,
  'por_pagar',coalesce(sum(amount-paid) FILTER(WHERE tipo='GASTO'),0)::text,
  'cobros_vencidos',coalesce(sum(amount-paid) FILTER(WHERE tipo='INGRESO' AND vencimiento<cutoff),0)::text,
  'pagos_vencidos',coalesce(sum(amount-paid) FILTER(WHERE tipo='GASTO' AND vencimiento<cutoff),0)::text
 ) INTO totals FROM(SELECT m.*,round(m.monto::numeric,2) amount,public.ganpro_paid(m.id,end_ms) paid FROM public.movimientos_financieros m WHERE ledger_version=1 AND coalesce(adopcion_fecha,fecha)<end_ms AND (anulado_en IS NULL OR anulado_en>=end_ms)) q;
 SELECT totals||jsonb_build_object('cobros',coalesce(sum(monto) FILTER(WHERE monto>0),0)::text,'pagos',(-coalesce(sum(monto) FILTER(WHERE monto<0),0))::text,'flujo',coalesce(sum(monto),0)::text) INTO totals FROM public.asientos_caja WHERE fecha>=start_ms AND fecha<end_ms AND transferencia_id IS NULL;
 SELECT jsonb_build_object('cantidad',count(*),'monto',coalesce(sum(monto::numeric),0)::text,'filas',(SELECT coalesce(jsonb_agg(x),'[]') FROM (SELECT id,tipo,descripcion,fecha,monto::text FROM public.movimientos_financieros WHERE ledger_version=0 ORDER BY fecha DESC LIMIT 100) x)) INTO legacy FROM public.movimientos_financieros WHERE ledger_version=0;
 RETURN jsonb_build_object('mes',p_month,'cuentas',accounts,'documentos',docs,'asientos',entries,'totales',totals,'anteriores',legacy);
END $$;
REVOKE ALL ON FUNCTION public.ganpro_ledger_snapshot(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ganpro_ledger_snapshot(text) TO authenticated;

-- 20261109000023_legacy_adoption.sql / SHA256 02adb015c2aa77cc2cf2bd02b6fcdec8494c401f5875cacfaa2fa954f8f2828b
CREATE FUNCTION public.ganpro_finance_adopt(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE doc public.movimientos_financieros; ts bigint:=(d->>'fecha')::bigint; paid numeric; BEGIN
 PERFORM public.ganpro_assert_open(ts);
 SELECT * INTO doc FROM public.movimientos_financieros WHERE id=d->>'id' AND ledger_version=0;
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 IF ts<doc.fecha OR nullif(trim(d->>'contraparte'),'') IS NULL OR d->>'conciliado' !~ '^\d{1,12}(\.\d{1,2})?$' THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 paid=(d->>'conciliado')::numeric;
 IF paid>round(doc.monto::numeric,2) OR doc.monto<=0 THEN RAISE EXCEPTION 'GANPRO_INSUFFICIENT_BALANCE'; END IF;
 IF (d->>'vencimiento')::bigint<doc.fecha THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
 UPDATE public.movimientos_financieros SET ledger_version=1,adopcion_fecha=ts,saldo_previo_conciliado=paid,
 contraparte=d->>'contraparte',vencimiento=(d->>'vencimiento')::bigint,cobrado=paid>=round(monto::numeric,2) WHERE id=doc.id;
 RETURN jsonb_build_object('id',doc.id,'message','Movimiento conciliado sin duplicar comprobantes ni crear caja');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_finance_adopt(jsonb) FROM PUBLIC;

-- 20261109000024_health_roles.sql / SHA256 9f9253873d4e5db72f95d4072c997173ef1251b5b584f7437538c1697c6f5803
CREATE FUNCTION public.ganpro_health_apply(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE animal text; lot text; product public.operations_catalog; ts bigint:=(d->>'fecha')::bigint; BEGIN
 SELECT * INTO product FROM public.operations_catalog WHERE id=d->>'operation_id';
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 IF ts IS NULL OR ts<=0 OR (to_timestamp(ts/1000.0) AT TIME ZONE 'America/Argentina/Buenos_Aires')::date>(clock_timestamp() AT TIME ZONE 'America/Argentina/Buenos_Aires')::date THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF d->>'destino'='animal' THEN
  SELECT id INTO animal FROM public.animals WHERE upper(trim(id_caravana))=upper(trim(d->>'caravana')) AND estado='ACTIVO';
  IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 ELSIF d->>'destino'='lote' THEN
  SELECT id INTO lot FROM public.lotes WHERE id=d->>'lote_id';
  IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 ELSE RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 INSERT INTO public.operation_logs(animal_id,lote_id,operation_id,fecha_aplicacion,fecha_fin_carencia,dosis,producto_lote,acta_numero,responsable)
 VALUES(animal,lot,product.id,ts,CASE WHEN product.dias_carencia>0 THEN ts+(product.dias_carencia*86400000)::bigint END,(d->>'dosis')::float8,d->>'producto_lote',d->>'acta_numero',d->>'responsable');
 IF d->>'scheduled_id' IS NOT NULL THEN
  UPDATE public.scheduled_operations SET estado='COMPLETADO' WHERE id=d->>'scheduled_id' AND operation_id=product.id AND lote_id IS NOT DISTINCT FROM lot;
  IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 END IF;
 RETURN jsonb_build_object('message','Aplicación y calendario guardados');
END $$;
CREATE OR REPLACE FUNCTION public.ganpro_crear_perfil() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
BEGIN
 PERFORM pg_advisory_xact_lock(20261109,2);
 INSERT INTO public.perfiles(id,email,nombre,rol) VALUES(NEW.id,NEW.email,coalesce(NEW.raw_user_meta_data->>'nombre',split_part(NEW.email,'@',1)),CASE WHEN EXISTS(SELECT 1 FROM public.perfiles) THEN 'asesor' ELSE 'admin' END);
 RETURN NEW;
END $$;
CREATE TRIGGER ganpro_lock_profiles BEFORE INSERT OR UPDATE OR DELETE ON public.perfiles FOR EACH STATEMENT EXECUTE FUNCTION public.ganpro_lock_statement();
CREATE FUNCTION public.ganpro_last_admin() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
BEGIN
 IF OLD.rol='admin' AND (TG_OP='DELETE' OR NEW.rol<>'admin') AND (SELECT count(*) FROM public.perfiles WHERE rol='admin')<=1 THEN RAISE EXCEPTION 'GANPRO_LAST_ADMIN'; END IF;
 RETURN coalesce(NEW,OLD);
END $$;
CREATE TRIGGER ganpro_last_admin BEFORE UPDATE OR DELETE ON public.perfiles FOR EACH ROW EXECUTE FUNCTION public.ganpro_last_admin();
REVOKE ALL ON FUNCTION public.ganpro_health_apply(jsonb),public.ganpro_last_admin() FROM PUBLIC;

-- 20261110000025_operational_tables.sql / SHA256 8ab104d95e35fa65961c4f6c8bafbbdbfff8b026e88c37c96c7871aaab5dbd8f
ALTER TABLE public.operation_logs ADD COLUMN receptores_fijados boolean NOT NULL DEFAULT false,
 ADD COLUMN cantidad_animales int, ADD COLUMN costo_total numeric(16,2);
CREATE TABLE public.aplicacion_animales(
 id text PRIMARY KEY DEFAULT gen_random_uuid()::text, aplicacion_id text NOT NULL REFERENCES public.operation_logs(id) ON DELETE RESTRICT,
 animal_id text NOT NULL REFERENCES public.animals(id) ON DELETE RESTRICT, UNIQUE(aplicacion_id,animal_id)
);
CREATE TABLE public.insumos_campo(
 id text PRIMARY KEY DEFAULT gen_random_uuid()::text,nombre text NOT NULL,
 tipo text NOT NULL CHECK(tipo IN('ALIMENTO','MEDICAMENTO','OTRO')),unidad text NOT NULL CHECK(unidad IN('KG','DOSIS','UNIDAD','ML')),
 suplemento_id text UNIQUE REFERENCES public.suplementos(id),operation_id text UNIQUE REFERENCES public.operations_catalog(id),
 cantidad numeric(18,4) NOT NULL CHECK(cantidad>=0),valor numeric(16,2) NOT NULL CHECK(valor>=0),fecha_apertura bigint NOT NULL,
 CHECK((tipo='ALIMENTO' AND unidad='KG' AND suplemento_id IS NOT NULL) OR (tipo<>'ALIMENTO' AND suplemento_id IS NULL))
);
CREATE TABLE public.insumo_partidas(
 id text PRIMARY KEY DEFAULT gen_random_uuid()::text,insumo_id text NOT NULL REFERENCES public.insumos_campo(id),
 nombre text NOT NULL,cantidad numeric(18,4) NOT NULL CHECK(cantidad>=0),caducidad bigint,UNIQUE(insumo_id,nombre)
);
CREATE TABLE public.insumo_movimientos(
 id text PRIMARY KEY DEFAULT gen_random_uuid()::text,insumo_id text NOT NULL REFERENCES public.insumos_campo(id),
 cantidad numeric(18,4) NOT NULL,valor numeric(16,2) NOT NULL,fecha bigint NOT NULL,
 origen text NOT NULL CHECK(origen IN('APERTURA','COMPRA','CONSUMO')),referencia_id text,
 lote_id text REFERENCES public.lotes(id),potrero_id text REFERENCES public.potreros(id),partida_id text REFERENCES public.insumo_partidas(id),motivo text
);
ALTER TABLE public.movimientos_financieros ADD COLUMN es_inventario boolean NOT NULL DEFAULT false;
ALTER TABLE public.potrero_feeding_logs ADD COLUMN costo_total numeric(16,2),ADD COLUMN snapshot_formula jsonb;
ALTER TABLE public.animals ADD COLUMN madre_id text REFERENCES public.animals(id),ADD COLUMN padre_id text REFERENCES public.animals(id);
CREATE TABLE public.repro_ciclos(
 id text PRIMARY KEY DEFAULT gen_random_uuid()::text,madre_id text NOT NULL REFERENCES public.animals(id),padre_id text REFERENCES public.animals(id),
 servicio_id text NOT NULL REFERENCES public.servicios(id),fecha_servicio bigint NOT NULL,
 estado text NOT NULL DEFAULT 'SERVIDA' CHECK(estado IN('SERVIDA','PRENADA','VACIA','PARIDA','DESTETADA','PERDIDA')),
 fecha_tacto bigint,fecha_parto bigint,ternero_id text UNIQUE REFERENCES public.animals(id),fecha_destete bigint,peso_destete numeric(10,2)
);
CREATE UNIQUE INDEX repro_cycle_open ON public.repro_ciclos(madre_id) WHERE estado NOT IN('VACIA','DESTETADA','PERDIDA');
CREATE TABLE public.planes_pastoreo(
 id text PRIMARY KEY DEFAULT gen_random_uuid()::text,lote_id text NOT NULL REFERENCES public.lotes(id),potrero_id text NOT NULL REFERENCES public.potreros(id),
 entrada bigint NOT NULL,salida bigint NOT NULL CHECK(salida>entrada),descanso_dias int NOT NULL CHECK(descanso_dias BETWEEN 1 AND 365),
 forraje_kg_ms_ha numeric(12,2) NOT NULL CHECK(forraje_kg_ms_ha>0),remanente_kg_ms_ha numeric(12,2) NOT NULL CHECK(remanente_kg_ms_ha>=0),
 consumo_ev_dia numeric(10,2) NOT NULL CHECK(consumo_ev_dia>0),
 estado text NOT NULL DEFAULT 'PLANIFICADO' CHECK(estado IN('PLANIFICADO','EN_CURSO','COMPLETADO')),animales text[],entrada_real bigint,salida_real bigint
);
CREATE TABLE public.inventario_cierres(
 id text PRIMARY KEY DEFAULT gen_random_uuid()::text,fecha bigint NOT NULL UNIQUE,cabezas int NOT NULL,kg numeric(18,2) NOT NULL,
 valor_animales numeric(18,2) NOT NULL,valor_insumos numeric(18,2) NOT NULL,animales jsonb NOT NULL,insumos jsonb NOT NULL,
 resultado jsonb,actor_id uuid NOT NULL REFERENCES auth.users(id),created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE public.banco_extractos(
 id text PRIMARY KEY DEFAULT gen_random_uuid()::text,cuenta_id text NOT NULL REFERENCES public.cuentas_caja(id),desde bigint NOT NULL,hasta bigint NOT NULL,
 saldo_inicial numeric(16,2) NOT NULL,saldo_final numeric(16,2) NOT NULL,CHECK(hasta>=desde)
);
CREATE TABLE public.banco_lineas(
 id text PRIMARY KEY DEFAULT gen_random_uuid()::text,extracto_id text NOT NULL REFERENCES public.banco_extractos(id),cuenta_id text NOT NULL REFERENCES public.cuentas_caja(id),
 fecha bigint NOT NULL,referencia text NOT NULL,descripcion text NOT NULL,monto numeric(16,2) NOT NULL CHECK(monto<>0),
 asiento_id text UNIQUE REFERENCES public.asientos_caja(id),UNIQUE(cuenta_id,referencia)
);
CREATE TABLE public.documentos_comprobantes(
 id text PRIMARY KEY DEFAULT gen_random_uuid()::text,movimiento_id text NOT NULL REFERENCES public.movimientos_financieros(id),
 nombre text NOT NULL,path text NOT NULL UNIQUE,sha256 text NOT NULL,actor_id uuid NOT NULL REFERENCES auth.users(id),created_at timestamptz NOT NULL DEFAULT now()
);
DO $$ DECLARE t text; BEGIN
 FOREACH t IN ARRAY ARRAY['aplicacion_animales','insumos_campo','insumo_partidas','insumo_movimientos','repro_ciclos','planes_pastoreo','inventario_cierres','banco_extractos','banco_lineas','documentos_comprobantes'] LOOP
  EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY',t);
  EXECUTE format('CREATE POLICY staff_read ON public.%I FOR SELECT TO authenticated USING (public.ganpro_rol() IS NOT NULL)',t);
  EXECUTE format('GRANT SELECT ON public.%I TO authenticated',t);
  EXECUTE format('CREATE TRIGGER ganpro_lock_write BEFORE INSERT OR UPDATE OR DELETE ON public.%I FOR EACH STATEMENT EXECUTE FUNCTION public.ganpro_lock_statement()',t);
  EXECUTE format('CREATE TRIGGER ganpro_audit AFTER INSERT OR UPDATE OR DELETE ON public.%I FOR EACH ROW EXECUTE FUNCTION public.ganpro_audit_row()',t);
 END LOOP;
END $$;
CREATE INDEX ON public.aplicacion_animales(animal_id);
CREATE INDEX ON public.insumo_movimientos(fecha,lote_id);

-- 20261110000026_treatment_recipients.sql / SHA256 94932506b1f6b63414beea6a7456ef46a620ac7d4f9af28f4c981ade030e1615
-- Reconstruct membership from recorded transfers, using the origin for the first future transfer.
CREATE FUNCTION public.ganpro_animals_at(ts bigint) RETURNS TABLE(id text,lote_id text,potrero_id text)
LANGUAGE sql STABLE SET search_path=public AS $$
 SELECT a.id,
 CASE WHEN past.id IS NOT NULL THEN past.lote_destino_id WHEN future.id IS NOT NULL THEN future.lote_origen_id ELSE a.lote_id END,
 CASE WHEN past.id IS NOT NULL THEN past.potrero_destino_id WHEN future.id IS NOT NULL THEN future.potrero_origen_id ELSE a.potrero_id END
 FROM public.animals a
 LEFT JOIN LATERAL(SELECT * FROM public.animal_movements m WHERE m.animal_id=a.id AND fecha<=ts ORDER BY fecha DESC,created_at DESC LIMIT 1) past ON true
 LEFT JOIN LATERAL(SELECT * FROM public.animal_movements m WHERE m.animal_id=a.id AND fecha>ts ORDER BY fecha,created_at LIMIT 1) future ON true
 LEFT JOIN LATERAL(SELECT tipo,valor FROM public.eventos e WHERE e.animal_id=a.id AND timestamp<=ts AND tipo IN('COMPRA','NACIMIENTO','VENTA','MUERTE','ANULACION') ORDER BY timestamp DESC,created_at DESC LIMIT 1) life ON true
 WHERE coalesce((SELECT min(timestamp) FROM public.eventos WHERE animal_id=a.id AND tipo IN('COMPRA','NACIMIENTO')),a.created_at)<=ts
 AND CASE WHEN life.tipo IN('VENTA','MUERTE') THEN false WHEN life.tipo='ANULACION' THEN life.valor>0
 WHEN life.tipo IN('COMPRA','NACIMIENTO') THEN true ELSE a.estado='ACTIVO' OR a.updated_at>ts END
$$;
CREATE FUNCTION public.ganpro_capture_recipients() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE n int; unit_cost numeric; used jsonb; supply public.insumos_campo; BEGIN
 INSERT INTO public.aplicacion_animales(aplicacion_id,animal_id)
 SELECT NEW.id,a.id FROM public.ganpro_animals_at(NEW.fecha_aplicacion) a
 WHERE (NEW.animal_id IS NOT NULL AND a.id=NEW.animal_id) OR (NEW.animal_id IS NULL AND NEW.lote_id IS NOT NULL AND a.lote_id=NEW.lote_id);
 GET DIAGNOSTICS n=ROW_COUNT;
 IF n=0 THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 SELECT costo_unitario INTO unit_cost FROM public.operations_catalog WHERE id=NEW.operation_id;
 IF NEW.insumo_id IS NOT NULL OR EXISTS(SELECT 1 FROM public.insumos_campo WHERE operation_id=NEW.operation_id) THEN
  SELECT * INTO supply FROM public.insumos_campo WHERE id=NEW.insumo_id AND operation_id=NEW.operation_id AND tipo='MEDICAMENTO';
  IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_UNMANAGED_SUPPLY'; END IF;
  used=public.ganpro_supply_consume(jsonb_build_object('insumo_id',supply.id,'cantidad',coalesce(NEW.dosis,1)*n,'fecha',NEW.fecha_aplicacion,'lote_id',NEW.lote_id,'partida_id',NEW.partida_id,'motivo','Aplicación sanitaria','referencia_id',NEW.id));
  unit_cost=(used->>'costo')::numeric/nullif(coalesce(NEW.dosis,1)*n,0);
 END IF;
 UPDATE public.operation_logs SET receptores_fijados=true,cantidad_animales=n,costo_total=unit_cost*coalesce(NEW.dosis,1)*n WHERE id=NEW.id;
 RETURN NEW;
END $$;
CREATE TRIGGER capture_recipients AFTER INSERT ON public.operation_logs FOR EACH ROW EXECUTE FUNCTION public.ganpro_capture_recipients();
CREATE FUNCTION public.ganpro_animal_withdrawal(ident text,ts bigint) RETURNS boolean LANGUAGE sql STABLE SET search_path=public AS $$
 SELECT EXISTS(SELECT 1 FROM public.operation_logs l WHERE fecha_aplicacion<=ts AND fecha_fin_carencia>ts AND
 (EXISTS(SELECT 1 FROM public.aplicacion_animales r WHERE r.aplicacion_id=l.id AND animal_id=ident)
 OR (NOT l.receptores_fijados AND (l.animal_id=ident OR EXISTS(SELECT 1 FROM public.ganpro_animals_at(l.fecha_aplicacion) a WHERE a.id=ident AND a.lote_id=l.lote_id)))))
$$;
-- Prevent the mobile v3 push or REST from rewriting a fixed treatment's recipients, dose or costs.
CREATE FUNCTION public.ganpro_protect_treatment() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
BEGIN
 IF OLD.receptores_fijados AND (TG_OP='DELETE' OR (to_jsonb(NEW)-ARRAY['updated_at','server_created_at','server_updated_at','synced_at']) IS DISTINCT FROM (to_jsonb(OLD)-ARRAY['updated_at','server_created_at','server_updated_at','synced_at'])) THEN RAISE EXCEPTION 'GANPRO_REVERSAL_REQUIRED'; END IF;
 RETURN coalesce(NEW,OLD);
END $$;
CREATE TRIGGER protect_treatment BEFORE UPDATE OR DELETE ON public.operation_logs FOR EACH ROW EXECUTE FUNCTION public.ganpro_protect_treatment();
REVOKE ALL ON FUNCTION public.ganpro_animals_at(bigint),public.ganpro_capture_recipients(),public.ganpro_animal_withdrawal(text,bigint),public.ganpro_protect_treatment() FROM PUBLIC;

-- 20261110000027_sale_withdrawal.sql / SHA256 d9c9245caa7761e314bc502ef2f7fbdc3fc49ce0805bbdf0c45eee207a2753c9
CREATE OR REPLACE FUNCTION public.ganpro_stock_movement(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE kind text:=d->>'tipo'; ts bigint:=(d->>'fecha')::bigint; tag text; tags text[];
 a public.animals; ids text[]:='{}'; cat text; sex text; amount jsonb; plan public.escenario_lineas; BEGIN
 PERFORM public.ganpro_assert_open(ts);
 IF kind IS NULL OR kind NOT IN('VENTA','COMPRA','MUERTE','NACIMIENTO','TRASLADO') THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 SELECT array_agg(upper(trim(value))) INTO tags FROM jsonb_array_elements_text(d->'caravanas');
 IF coalesce(cardinality(tags),0)=0 OR cardinality(tags)>1000 OR EXISTS(SELECT 1 FROM unnest(tags) x GROUP BY x HAVING count(*)>1) THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF d->>'lote_destino_id' IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.lotes WHERE id=d->>'lote_destino_id')
 OR d->>'potrero_destino_id' IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.potreros WHERE id=d->>'potrero_destino_id') THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 IF kind IN('VENTA','COMPRA') THEN PERFORM public.ganpro_money(d->>'monto'); END IF;
 IF kind='VENTA' AND (d->>'kg' IS NULL OR (d->>'kg')::numeric<=0) THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF d->>'escenario_linea_id' IS NOT NULL THEN
  SELECT * INTO plan FROM public.escenario_lineas WHERE id=d->>'escenario_linea_id';
  IF NOT FOUND OR plan.movimiento_id IS NOT NULL OR plan.tipo<>kind OR plan.cabezas<>cardinality(tags) THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 END IF;
 FOREACH tag IN ARRAY tags LOOP
  IF kind IN('COMPRA','NACIMIENTO') THEN
   sex=coalesce(d->>'sexo','H'); cat=coalesce(d->>'categoria',CASE WHEN sex='M' THEN 'Ternero' ELSE 'Ternera' END);
   IF kind='NACIMIENTO' AND cat NOT IN('Ternero','Ternera') THEN RAISE EXCEPTION 'GANPRO_SEX_CATEGORY'; END IF;
   INSERT INTO public.animals(id_caravana,sexo,categoria,estado,fecha_nacimiento,peso_actual,lote_id,potrero_id)
   VALUES(tag,sex,cat,'ACTIVO',CASE WHEN kind='NACIMIENTO' THEN ts END,
   (d->>'kg')::float8/cardinality(tags),d->>'lote_destino_id',d->>'potrero_destino_id') RETURNING * INTO a;
   INSERT INTO public.eventos(animal_id,tipo,timestamp,notas,dte_numero) VALUES(a.id,kind,ts,d->>'notas',d->>'dte_numero');
   IF a.peso_actual IS NOT NULL THEN INSERT INTO public.eventos(animal_id,tipo,valor,timestamp) VALUES(a.id,'PESAJE',a.peso_actual,ts); END IF;
  ELSE
   SELECT * INTO a FROM public.animals WHERE upper(trim(id_caravana))=tag;
   IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
   IF a.estado<>'ACTIVO' THEN RAISE EXCEPTION 'GANPRO_INACTIVE_ANIMAL'; END IF;
   IF a.fecha_nacimiento>ts OR EXISTS(SELECT 1 FROM public.eventos WHERE animal_id=a.id AND timestamp>ts) OR EXISTS(SELECT 1 FROM public.animal_movements WHERE animal_id=a.id AND fecha>ts) THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
   IF kind='TRASLADO' THEN
    IF d->>'lote_destino_id' IS NULL AND d->>'potrero_destino_id' IS NULL THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
    INSERT INTO public.animal_movements(animal_id,potrero_origen_id,potrero_destino_id,lote_origen_id,lote_destino_id,fecha)
    VALUES(a.id,a.potrero_id,coalesce(d->>'potrero_destino_id',a.potrero_id),a.lote_id,coalesce(d->>'lote_destino_id',a.lote_id),ts);
    UPDATE public.animals SET potrero_id=coalesce(d->>'potrero_destino_id',potrero_id),lote_id=coalesce(d->>'lote_destino_id',lote_id) WHERE id=a.id;
   ELSE
    IF kind='VENTA' AND public.ganpro_animal_withdrawal(a.id,ts) THEN RAISE EXCEPTION 'GANPRO_WITHDRAWAL'; END IF;
    UPDATE public.animals SET estado=CASE WHEN kind='VENTA' THEN 'VENDIDO' ELSE 'MUERTO' END WHERE id=a.id;
    INSERT INTO public.eventos(animal_id,tipo,timestamp,notas,dte_numero) VALUES(a.id,kind,ts,d->>'notas',d->>'dte_numero');
   END IF;
  END IF;
  ids=array_append(ids,a.id);
 END LOOP;
 IF kind IN('VENTA','COMPRA') THEN
  amount=public.ganpro_finance_document(d||jsonb_build_object('tipo',CASE WHEN kind='VENTA' THEN 'INGRESO' ELSE 'GASTO' END,'categoria',kind,
   'descripcion',coalesce(d->>'notas',kind||' '||cardinality(tags)||' cabezas'),'cabezas',cardinality(tags),'animal_ids',to_jsonb(ids),
   'categoria_animal',(SELECT CASE WHEN count(DISTINCT categoria)=1 THEN min(categoria) END FROM public.animals WHERE id=ANY(ids)),
   'lote_id',(SELECT CASE WHEN count(DISTINCT lote_id)=1 THEN min(lote_id) END FROM public.animals WHERE id=ANY(ids))));
  IF kind='VENTA' THEN UPDATE public.animals SET venta_movimiento_id=amount->>'id' WHERE id=ANY(ids);
  ELSE UPDATE public.animals SET compra_movimiento_id=amount->>'id' WHERE id=ANY(ids); END IF;
  IF plan.id IS NOT NULL THEN UPDATE public.escenario_lineas SET movimiento_id=amount->>'id' WHERE id=plan.id; END IF;
 END IF;
 RETURN jsonb_build_object('message',kind||': '||cardinality(tags)||' animales registrados','id',amount->>'id');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_stock_movement(jsonb) FROM PUBLIC;

-- 20261110000028_supplies.sql / SHA256 0af84fa268456149e2319bc764e943b1bc92b5c4f988e62f607e2040039512a0
CREATE FUNCTION public.ganpro_supply_open(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE ident text; qty numeric:=(d->>'cantidad')::numeric; val numeric:=(d->>'valor_inicial')::numeric; ts bigint:=(d->>'fecha')::bigint; BEGIN
 PERFORM public.ganpro_assert_open(ts);
 IF d->>'cantidad' !~ '^\d{1,9}(\.\d{1,4})?$' OR d->>'valor_inicial' !~ '^\d{1,12}(\.\d{1,2})?$' THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF EXISTS(SELECT 1 FROM public.insumos_campo WHERE suplemento_id=d->>'suplemento_id' OR operation_id=d->>'operation_id') THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 IF qty IS NULL OR val IS NULL OR qty<>round(qty,4) OR val<>round(val,2) OR qty<0 OR val<0 OR (qty=0 AND val<>0) OR nullif(trim(d->>'nombre'),'') IS NULL THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF d->>'tipo'='ALIMENTO' AND NOT EXISTS(SELECT 1 FROM public.suplementos WHERE id=d->>'suplemento_id' AND coalesce(stock_kg,0)=qty) THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 INSERT INTO public.insumos_campo(nombre,tipo,unidad,suplemento_id,operation_id,cantidad,valor,fecha_apertura)
 VALUES(d->>'nombre',d->>'tipo',d->>'unidad',d->>'suplemento_id',d->>'operation_id',qty,val,ts) RETURNING id INTO ident;
 IF d->>'tipo'='MEDICAMENTO' AND qty>0 THEN
  IF d->>'partida' IS NULL OR d->>'caducidad' IS NULL OR (d->>'caducidad')::bigint<ts THEN RAISE EXCEPTION 'GANPRO_EXPIRED_BATCH'; END IF;
  INSERT INTO public.insumo_partidas(insumo_id,nombre,cantidad,caducidad) VALUES(ident,d->>'partida',qty,(d->>'caducidad')::bigint);
 END IF;
 INSERT INTO public.insumo_movimientos(insumo_id,cantidad,valor,fecha,origen,motivo) VALUES(ident,qty,val,ts,'APERTURA','Inventario inicial declarado; no genera caja');
 RETURN jsonb_build_object('id',ident,'message','Insumo incorporado con apertura sin generar caja');
END $$;
CREATE FUNCTION public.ganpro_supply_purchase(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE s public.insumos_campo; qty numeric:=(d->>'cantidad')::numeric; cost numeric:=public.ganpro_money(d->>'monto'); ts bigint:=(d->>'fecha')::bigint; doc jsonb; batch text; BEGIN
 PERFORM public.ganpro_assert_open(ts);
 SELECT * INTO s FROM public.insumos_campo WHERE id=d->>'insumo_id';
 IF d->>'cantidad' !~ '^\d{1,9}(\.\d{1,4})?$' THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF s.id IS NULL OR qty IS NULL OR qty<=0 OR qty<>round(qty,4) THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 IF ts<s.fecha_apertura OR EXISTS(SELECT 1 FROM public.insumo_movimientos WHERE insumo_id=s.id AND fecha>ts) THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
 IF s.tipo='MEDICAMENTO' AND (nullif(trim(d->>'partida'),'') IS NULL OR d->>'caducidad' IS NULL) THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF (d->>'caducidad')::bigint<ts THEN RAISE EXCEPTION 'GANPRO_EXPIRED_BATCH'; END IF;
 IF d->>'partida' IS NOT NULL THEN
  INSERT INTO public.insumo_partidas(insumo_id,nombre,cantidad,caducidad) VALUES(s.id,d->>'partida',qty,(d->>'caducidad')::bigint) RETURNING id INTO batch;
 END IF;
 doc=public.ganpro_finance_document(d||jsonb_build_object('tipo','GASTO','categoria',CASE WHEN s.tipo='ALIMENTO' THEN 'NUTRICION' WHEN s.tipo='MEDICAMENTO' THEN 'SANIDAD' ELSE 'OTRO' END,'descripcion','Compra de insumo: '||s.nombre));
 UPDATE public.movimientos_financieros SET es_inventario=true WHERE id=doc->>'id';
 UPDATE public.insumos_campo SET cantidad=cantidad+qty,valor=valor+cost WHERE id=s.id;
 INSERT INTO public.insumo_movimientos(insumo_id,cantidad,valor,fecha,origen,referencia_id,partida_id) VALUES(s.id,qty,cost,ts,'COMPRA',doc->>'id',batch);
 IF s.suplemento_id IS NOT NULL THEN UPDATE public.suplementos SET stock_kg=s.cantidad+qty WHERE id=s.suplemento_id; END IF;
 RETURN doc||jsonb_build_object('message','Compra, existencias y obligación guardadas juntas');
END $$;
CREATE FUNCTION public.ganpro_supply_consume(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE s public.insumos_campo; qty numeric:=(d->>'cantidad')::numeric; ts bigint:=(d->>'fecha')::bigint; cost numeric; ident text; batch public.insumo_partidas; BEGIN
 PERFORM public.ganpro_assert_open(ts);
 SELECT * INTO s FROM public.insumos_campo WHERE id=d->>'insumo_id';
 IF d->>'cantidad' !~ '^\d{1,9}(\.\d{1,4})?$' THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF s.id IS NULL OR qty IS NULL OR qty<=0 OR qty<>round(qty,4) THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF ts<s.fecha_apertura OR EXISTS(SELECT 1 FROM public.insumo_movimientos WHERE insumo_id=s.id AND fecha>ts) THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
 IF qty>s.cantidad THEN RAISE EXCEPTION 'GANPRO_INSUFFICIENT_STOCK'; END IF;
 IF d->>'lote_id' IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.lotes WHERE id=d->>'lote_id') THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 IF s.tipo='MEDICAMENTO' OR d->>'partida_id' IS NOT NULL THEN
  SELECT * INTO batch FROM public.insumo_partidas WHERE id=d->>'partida_id' AND insumo_id=s.id;
  IF NOT FOUND OR batch.cantidad<qty THEN RAISE EXCEPTION 'GANPRO_INSUFFICIENT_STOCK'; END IF;
  IF batch.caducidad IS NULL OR batch.caducidad<ts THEN RAISE EXCEPTION 'GANPRO_EXPIRED_BATCH'; END IF;
  UPDATE public.insumo_partidas SET cantidad=cantidad-qty WHERE id=batch.id;
 END IF;
 cost=CASE WHEN qty=s.cantidad THEN s.valor ELSE round(s.valor*qty/nullif(s.cantidad,0),2) END;
 UPDATE public.insumos_campo SET cantidad=cantidad-qty,valor=valor-cost WHERE id=s.id;
 INSERT INTO public.insumo_movimientos(insumo_id,cantidad,valor,fecha,origen,lote_id,potrero_id,partida_id,motivo,referencia_id)
 VALUES(s.id,-qty,-cost,ts,'CONSUMO',d->>'lote_id',d->>'potrero_id',batch.id,d->>'motivo',d->>'referencia_id') RETURNING id INTO ident;
 IF s.suplemento_id IS NOT NULL THEN UPDATE public.suplementos SET stock_kg=s.cantidad-qty WHERE id=s.suplemento_id; END IF;
 RETURN jsonb_build_object('id',ident,'costo',cost,'message','Consumo registrado con costo histórico; no genera otro pago');
END $$;
CREATE FUNCTION public.ganpro_protect_supply() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
BEGIN
 IF NEW.stock_kg IS DISTINCT FROM OLD.stock_kg AND EXISTS(SELECT 1 FROM public.insumos_campo WHERE suplemento_id=OLD.id)
 AND coalesce(current_setting('ganpro.command',true),'') NOT IN('supply.purchase','supply.consume','nutrition.deliver','health.apply') THEN RAISE EXCEPTION 'GANPRO_MANAGED_STOCK'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER protect_supply BEFORE UPDATE ON public.suplementos FOR EACH ROW EXECUTE FUNCTION public.ganpro_protect_supply();
REVOKE ALL ON FUNCTION public.ganpro_supply_open(jsonb),public.ganpro_supply_purchase(jsonb),public.ganpro_supply_consume(jsonb),public.ganpro_protect_supply() FROM PUBLIC;

-- 20261110000029_nutrition_atomic.sql / SHA256 f27df00ccb5d38eb351b59d7fcc4c617956fe2d4c91d456bce55b0fa634c50dd
ALTER TABLE public.operation_logs ADD COLUMN insumo_id text REFERENCES public.insumos_campo(id),ADD COLUMN partida_id text REFERENCES public.insumo_partidas(id);
ALTER TABLE public.potrero_feeding_logs ADD COLUMN lote_id text REFERENCES public.lotes(id);
CREATE FUNCTION public.ganpro_nutrition_formula(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE total numeric; BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.raciones WHERE id=d->>'racion_id') OR jsonb_typeof(d->'items')<>'array' OR jsonb_array_length(d->'items')=0 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 SELECT sum((x->>'porcentaje')::numeric) INTO total FROM jsonb_array_elements(d->'items') x;
 IF abs(total-100)>0.001 OR EXISTS(SELECT 1 FROM jsonb_array_elements(d->'items') x WHERE (x->>'porcentaje')::numeric<=0 OR NOT EXISTS(SELECT 1 FROM public.suplementos WHERE id=x->>'suplemento_id'))
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(d->'items') x GROUP BY x->>'suplemento_id' HAVING count(*)>1) THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 DELETE FROM public.racion_ingredientes WHERE racion_id=d->>'racion_id';
 INSERT INTO public.racion_ingredientes(racion_id,suplemento_id,porcentaje) SELECT d->>'racion_id',x->>'suplemento_id',(x->>'porcentaje')::float8 FROM jsonb_array_elements(d->'items') x;
 RETURN jsonb_build_object('message','Fórmula guardada completa');
END $$;
CREATE FUNCTION public.ganpro_nutrition_deliver(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE ts bigint:=(d->>'fecha')::bigint; qty numeric:=(d->>'cantidad_kg')::numeric; item record; ident text; cost numeric:=0; used jsonb; formula jsonb; part_qty numeric; allocated numeric:=0; idx int:=0; ingredients int; BEGIN
 PERFORM public.ganpro_assert_open(ts);
 IF qty IS NULL OR qty<=0 OR NOT EXISTS(SELECT 1 FROM public.ganpro_animals_at(ts) WHERE lote_id=d->>'lote_id' AND potrero_id=d->>'potrero_id') THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 SELECT jsonb_agg(to_jsonb(i)) INTO formula FROM public.racion_ingredientes i WHERE racion_id=d->>'racion_id';
 IF formula IS NULL OR abs((SELECT sum((x->>'porcentaje')::numeric) FROM jsonb_array_elements(formula) x)-100)>0.001 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 INSERT INTO public.potrero_feeding_logs(potrero_id,lote_id,racion_id,cantidad_kg,fecha,notas,snapshot_formula) VALUES(d->>'potrero_id',d->>'lote_id',d->>'racion_id',qty,ts,d->>'notas',formula) RETURNING id INTO ident;
 SELECT count(*) INTO ingredients FROM public.racion_ingredientes WHERE racion_id=d->>'racion_id';
 FOR item IN SELECT i.*,s.id insumo FROM public.racion_ingredientes i LEFT JOIN public.insumos_campo s ON s.suplemento_id=i.suplemento_id WHERE racion_id=d->>'racion_id' ORDER BY i.id LOOP
  IF item.insumo IS NULL THEN RAISE EXCEPTION 'GANPRO_UNMANAGED_SUPPLY'; END IF;
  idx=idx+1;part_qty=CASE WHEN idx=ingredients THEN qty-allocated ELSE least(qty-allocated,round(qty*item.porcentaje::numeric/100,4)) END;allocated=allocated+part_qty;
  IF part_qty=0 THEN CONTINUE; END IF;
  used=public.ganpro_supply_consume(jsonb_build_object('insumo_id',item.insumo,'cantidad',part_qty,'fecha',ts,'lote_id',d->>'lote_id','potrero_id',d->>'potrero_id','motivo','Entrega de ración','referencia_id',ident));
  cost=cost+(used->>'costo')::numeric;
 END LOOP;
 UPDATE public.potrero_feeding_logs SET costo_total=cost WHERE id=ident;
 RETURN jsonb_build_object('id',ident,'message','Entrega, costos y descuento de ingredientes guardados juntos');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_nutrition_formula(jsonb),public.ganpro_nutrition_deliver(jsonb) FROM PUBLIC;

-- 20261110000030_health_inventory.sql / SHA256 7fb10a63dce0aae1a533276bca8d0ae3909762ddc696400f5e3a184dbe3bbb93
CREATE OR REPLACE FUNCTION public.ganpro_health_apply(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE animal text; lot text; product public.operations_catalog; ts bigint:=(d->>'fecha')::bigint; BEGIN
 SELECT * INTO product FROM public.operations_catalog WHERE id=d->>'operation_id';
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 IF d->>'dosis' IS NOT NULL AND ((d->>'dosis')::numeric<=0 OR (d->>'dosis')::numeric='NaN'::numeric) THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF ts IS NULL OR ts<=0 OR (to_timestamp(ts/1000.0) AT TIME ZONE 'America/Argentina/Buenos_Aires')::date>(clock_timestamp() AT TIME ZONE 'America/Argentina/Buenos_Aires')::date THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF d->>'destino'='animal' THEN
  SELECT id INTO animal FROM public.animals WHERE upper(trim(id_caravana))=upper(trim(d->>'caravana')) AND estado='ACTIVO';
  IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 ELSIF d->>'destino'='lote' THEN
  SELECT id INTO lot FROM public.lotes WHERE id=d->>'lote_id';
  IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 ELSE RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 INSERT INTO public.operation_logs(animal_id,lote_id,operation_id,fecha_aplicacion,fecha_fin_carencia,dosis,producto_lote,acta_numero,responsable,insumo_id,partida_id)
 VALUES(animal,lot,product.id,ts,CASE WHEN product.dias_carencia>0 THEN ts+(product.dias_carencia*86400000)::bigint END,(d->>'dosis')::float8,d->>'producto_lote',d->>'acta_numero',d->>'responsable',d->>'insumo_id',d->>'partida_id');
 IF d->>'scheduled_id' IS NOT NULL THEN
  UPDATE public.scheduled_operations SET estado='COMPLETADO' WHERE id=d->>'scheduled_id' AND operation_id=product.id AND lote_id IS NOT DISTINCT FROM lot;
  IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 END IF;
 RETURN jsonb_build_object('message','Aplicación y calendario guardados');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_health_apply(jsonb) FROM PUBLIC;

-- 20261110000031_inventory_guard.sql / SHA256 cc2cea3dc5e821db06943c56e70eb77ed36a8f5d81e6c77acc942afcae39a03b
CREATE OR REPLACE FUNCTION public.ganpro_guard_managed_document() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE cmd text:=coalesce(current_setting('ganpro.command',true),''); BEGIN
 IF TG_OP='INSERT' THEN
  IF NEW.ledger_version=1 AND cmd NOT IN('stock.movement','finance.document','supply.purchase') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
  RETURN NEW;
 END IF;
 IF TG_OP='UPDATE' AND OLD.ledger_version=0 AND NEW.ledger_version=1 AND cmd<>'finance.adopt' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF TG_OP='UPDATE' AND OLD.es_inventario AND NEW.anulado_en IS DISTINCT FROM OLD.anulado_en THEN RAISE EXCEPTION 'GANPRO_REVERSAL_REQUIRED'; END IF;
 IF OLD.ledger_version=1 THEN
  IF TG_OP='DELETE' THEN RAISE EXCEPTION 'GANPRO_REVERSAL_REQUIRED'; END IF;
  IF cmd NOT IN('finance.settle','finance.reverse','finance.void','stock.movement','finance.document','supply.purchase') AND
   (to_jsonb(NEW)-ARRAY['server_updated_at','updated_at','dte_estado']) IS DISTINCT FROM (to_jsonb(OLD)-ARRAY['server_updated_at','updated_at','dte_estado']) THEN
   RAISE EXCEPTION 'GANPRO_CONFLICT' USING ERRCODE='40001';
  END IF;
  IF NEW.ledger_version<>OLD.ledger_version THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 END IF;
 RETURN coalesce(NEW,OLD);
END $$;
REVOKE ALL ON FUNCTION public.ganpro_guard_managed_document() FROM PUBLIC;

-- 20261110000032_reproduction.sql / SHA256 f85a642016e2d9320292f7438f371d2eae2ba35fa2eb1952d0b4056313433799
CREATE FUNCTION public.ganpro_repro_cycle(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE mother public.animals; service public.servicios; ts bigint:=(d->>'fecha')::bigint; ident text; BEGIN
 PERFORM public.ganpro_assert_open(ts);
 SELECT * INTO mother FROM public.animals WHERE id=d->>'madre_id' AND sexo='H' AND categoria IN('Vaca','Vaquillona') AND estado='ACTIVO';
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_SEX_CATEGORY'; END IF;
 SELECT * INTO service FROM public.servicios WHERE id=d->>'servicio_id';
 IF NOT FOUND OR ts<service.fecha_entrada OR ts>coalesce(service.fecha_salida,ts) OR NOT EXISTS(SELECT 1 FROM public.ganpro_animals_at(ts) WHERE id=mother.id AND lote_id=service.lote_id) THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 IF d->>'padre_id' IS NOT NULL AND (NOT (d->>'padre_id'=ANY(service.toros)) OR NOT EXISTS(SELECT 1 FROM public.animals WHERE id=d->>'padre_id' AND sexo='M' AND categoria='Toro')) THEN RAISE EXCEPTION 'GANPRO_SEX_CATEGORY'; END IF;
 INSERT INTO public.repro_ciclos(madre_id,padre_id,servicio_id,fecha_servicio) VALUES(mother.id,d->>'padre_id',service.id,ts) RETURNING id INTO ident;
 RETURN jsonb_build_object('id',ident,'message','Ciclo individual vinculado al servicio');
END $$;
CREATE FUNCTION public.ganpro_repro_stage(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE cycle public.repro_ciclos; mother public.animals; calf public.animals; ts bigint:=(d->>'fecha')::bigint; weight numeric:=(d->>'peso')::numeric; BEGIN
 PERFORM public.ganpro_assert_open(ts);
 SELECT * INTO cycle FROM public.repro_ciclos WHERE id=d->>'id';
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 IF ts<coalesce(cycle.fecha_destete,cycle.fecha_parto,cycle.fecha_tacto,cycle.fecha_servicio) THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
 SELECT * INTO mother FROM public.animals WHERE id=cycle.madre_id;
 IF d->>'etapa'='TACTO' THEN
  IF cycle.estado<>'SERVIDA' OR d->>'resultado' NOT IN('PRENADA','VACIA') THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
  UPDATE public.repro_ciclos SET estado=d->>'resultado',fecha_tacto=ts WHERE id=cycle.id;
  INSERT INTO public.eventos(animal_id,tipo,timestamp,notas) VALUES(mother.id,'TACTO',ts,CASE WHEN d->>'resultado'='PRENADA' THEN 'tacto:prenada' ELSE 'tacto:vacia' END);
 ELSIF d->>'etapa'='PARTO' THEN
  IF cycle.estado<>'PRENADA' OR mother.estado<>'ACTIVO' OR weight IS NULL OR weight<=0 OR d->>'sexo' NOT IN('M','H') THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
  SELECT lote_id,potrero_id INTO mother.lote_id,mother.potrero_id FROM public.ganpro_animals_at(ts) WHERE id=mother.id;
  PERFORM public.ganpro_stock_movement(jsonb_build_object('tipo','NACIMIENTO','fecha',ts,'caravanas',jsonb_build_array(d->>'caravana'),'sexo',d->>'sexo','categoria',CASE WHEN d->>'sexo'='M' THEN 'Ternero' ELSE 'Ternera' END,'kg',weight,'lote_destino_id',mother.lote_id,'potrero_destino_id',mother.potrero_id));
  SELECT * INTO calf FROM public.animals WHERE id_caravana=upper(trim(d->>'caravana'));
  UPDATE public.animals SET madre_id=mother.id,padre_id=cycle.padre_id WHERE id=calf.id;
  UPDATE public.repro_ciclos SET estado='PARIDA',fecha_parto=ts,ternero_id=calf.id WHERE id=cycle.id;
  INSERT INTO public.eventos(animal_id,tipo,timestamp,notas) VALUES(mother.id,'PARTO',ts,'Cría: '||calf.id_caravana);
 ELSIF d->>'etapa'='PERDIDA' THEN
  IF cycle.estado NOT IN('SERVIDA','PRENADA','PARIDA') OR (cycle.ternero_id IS NOT NULL AND EXISTS(SELECT 1 FROM public.animals WHERE id=cycle.ternero_id AND estado='ACTIVO')) THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
  UPDATE public.repro_ciclos SET estado='PERDIDA' WHERE id=cycle.id;
  INSERT INTO public.eventos(animal_id,tipo,timestamp,notas) VALUES(mother.id,'PERDIDA_REPRODUCTIVA',ts,'Cierre de ciclo por pérdida');
 ELSIF d->>'etapa'='DESTETE' THEN
  IF cycle.estado<>'PARIDA' OR weight IS NULL OR weight<=0 OR weight>9999 THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
  SELECT * INTO calf FROM public.animals WHERE id=cycle.ternero_id AND estado='ACTIVO';
  IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_INACTIVE_ANIMAL'; END IF;
  IF EXISTS(SELECT 1 FROM public.eventos WHERE animal_id=calf.id AND timestamp>ts) THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
  INSERT INTO public.eventos(animal_id,tipo,timestamp,valor,notas) VALUES(calf.id,'DESTETE',ts,weight,'Madre: '||mother.id_caravana),(calf.id,'PESAJE',ts,weight,'Pesada de destete');
  UPDATE public.animals SET peso_actual=weight WHERE id=calf.id;
  UPDATE public.repro_ciclos SET estado='DESTETADA',fecha_destete=ts,peso_destete=weight WHERE id=cycle.id;
 ELSE RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 RETURN jsonb_build_object('message','Etapa, genealogía y stock actualizados juntos');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_repro_cycle(jsonb),public.ganpro_repro_stage(jsonb) FROM PUBLIC;

-- 20261110000033_grazing.sql / SHA256 c0f46d49a9c681956054620c7e9b0f9c9978be93027b151468306e4d5d738c2f
CREATE FUNCTION public.ganpro_grazing_plan(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE ident text; start_ bigint:=(d->>'entrada')::bigint; end_ bigint:=(d->>'salida')::bigint; p public.potreros; ev numeric; available numeric; needed numeric; BEGIN
 IF EXISTS(SELECT 1 FROM jsonb_each_text(d) WHERE key IN('forraje_kg_ms_ha','remanente_kg_ms_ha','consumo_ev_dia') AND value !~ '^\d{1,9}(\.\d{1,4})?$') THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF start_ IS NULL OR end_<=start_ OR (d->>'forraje_kg_ms_ha')::numeric<=(d->>'remanente_kg_ms_ha')::numeric THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 SELECT * INTO p FROM public.potreros WHERE id=d->>'potrero_id' AND hectareas>0;
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 IF EXISTS(SELECT 1 FROM public.planes_pastoreo WHERE (potrero_id=p.id OR lote_id=d->>'lote_id') AND estado<>'COMPLETADO' AND entrada<end_ AND salida>start_) THEN RAISE EXCEPTION 'GANPRO_GRAZING_CONFLICT'; END IF;
 IF EXISTS(SELECT 1 FROM public.planes_pastoreo WHERE potrero_id=p.id AND salida_real IS NOT NULL AND salida_real+descanso_dias*86400000.0>start_) THEN RAISE EXCEPTION 'GANPRO_REST_PERIOD'; END IF;
 IF EXISTS(SELECT 1 FROM public.animals a LEFT JOIN public.categorias_config c ON c.categoria=a.categoria WHERE a.lote_id=d->>'lote_id' AND estado='ACTIVO' AND c.ev IS NULL) THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 SELECT sum(c.ev) INTO ev FROM public.animals a JOIN public.categorias_config c ON c.categoria=a.categoria WHERE a.lote_id=d->>'lote_id' AND estado='ACTIVO';
 IF ev IS NULL THEN RAISE EXCEPTION 'GANPRO_INACTIVE_ANIMAL'; END IF;
 available=((d->>'forraje_kg_ms_ha')::numeric-(d->>'remanente_kg_ms_ha')::numeric)*p.hectareas;
 needed=ev*(d->>'consumo_ev_dia')::numeric*(end_-start_)/86400000.0;
 IF needed>available OR ev>p.capacidad_ev THEN RAISE EXCEPTION 'GANPRO_FORAGE_CAPACITY'; END IF;
 INSERT INTO public.planes_pastoreo(lote_id,potrero_id,entrada,salida,descanso_dias,forraje_kg_ms_ha,remanente_kg_ms_ha,consumo_ev_dia)
 VALUES(d->>'lote_id',p.id,start_,end_,(d->>'descanso_dias')::int,(d->>'forraje_kg_ms_ha')::numeric,(d->>'remanente_kg_ms_ha')::numeric,(d->>'consumo_ev_dia')::numeric) RETURNING id INTO ident;
 RETURN jsonb_build_object('id',ident,'message','Rotación planificada con balance forrajero');
END $$;
CREATE FUNCTION public.ganpro_grazing_stage(d jsonb,finishing boolean) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE plan public.planes_pastoreo; tags jsonb; ids text[]; ts bigint:=(d->>'fecha')::bigint; destination text; ev numeric; plot public.potreros; BEGIN
 PERFORM public.ganpro_assert_open(ts);
 SELECT * INTO plan FROM public.planes_pastoreo WHERE id=d->>'id';
 IF NOT FOUND OR (finishing AND plan.estado<>'EN_CURSO') OR (NOT finishing AND plan.estado<>'PLANIFICADO') THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 IF ts<coalesce(plan.entrada_real,plan.entrada) THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
 IF finishing THEN
  destination=d->>'potrero_destino_id';
  IF destination IS NULL OR destination=plan.potrero_id THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
  IF EXISTS(SELECT 1 FROM public.animals WHERE id=ANY(plan.animales) AND estado='ACTIVO' AND potrero_id IS DISTINCT FROM plan.potrero_id) THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
  SELECT jsonb_agg(id_caravana),array_agg(id) INTO tags,ids FROM public.animals WHERE id=ANY(plan.animales) AND estado='ACTIVO';
 ELSE
  destination=plan.potrero_id;
  IF ts>=plan.salida THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
  SELECT * INTO plot FROM public.potreros WHERE id=destination;
  SELECT sum(c.ev) INTO ev FROM public.animals a JOIN public.categorias_config c ON c.categoria=a.categoria WHERE a.lote_id=plan.lote_id AND a.estado='ACTIVO';
  IF ev>plot.capacidad_ev OR ev*plan.consumo_ev_dia*(plan.salida-ts)/86400000.0>(plan.forraje_kg_ms_ha-plan.remanente_kg_ms_ha)*plot.hectareas OR (SELECT count(*) FROM public.animals WHERE lote_id=plan.lote_id AND estado='ACTIVO')>plot.capacidad_cabezas THEN RAISE EXCEPTION 'GANPRO_FORAGE_CAPACITY'; END IF;
  IF EXISTS(SELECT 1 FROM public.animals WHERE estado='ACTIVO' AND potrero_id=destination AND lote_id IS DISTINCT FROM plan.lote_id) THEN RAISE EXCEPTION 'GANPRO_GRAZING_CONFLICT'; END IF;
  IF EXISTS(SELECT 1 FROM public.planes_pastoreo WHERE potrero_id=destination AND estado='EN_CURSO') OR EXISTS(SELECT 1 FROM public.planes_pastoreo WHERE potrero_id=destination AND salida_real IS NOT NULL AND salida_real+descanso_dias*86400000.0>ts) THEN RAISE EXCEPTION 'GANPRO_REST_PERIOD'; END IF;
  SELECT jsonb_agg(id_caravana),array_agg(id) INTO tags,ids FROM public.animals WHERE lote_id=plan.lote_id AND estado='ACTIVO';
 END IF;
 IF tags IS NULL THEN RAISE EXCEPTION 'GANPRO_INACTIVE_ANIMAL'; END IF;
 PERFORM public.ganpro_stock_movement(jsonb_build_object('tipo','TRASLADO','fecha',ts,'caravanas',tags,'potrero_destino_id',destination));
 UPDATE public.planes_pastoreo SET estado=CASE WHEN finishing THEN 'COMPLETADO' ELSE 'EN_CURSO' END,
 animales=coalesce(animales,ids),entrada_real=coalesce(entrada_real,ts),salida_real=CASE WHEN finishing THEN ts END WHERE id=plan.id;
 RETURN jsonb_build_object('message',CASE WHEN finishing THEN 'Salida registrada; comienza el descanso' ELSE 'Entrada registrada con traslado del lote' END);
END $$;
REVOKE ALL ON FUNCTION public.ganpro_grazing_plan(jsonb),public.ganpro_grazing_stage(jsonb,boolean) FROM PUBLIC;

-- 20261110000034_inventory_close.sql / SHA256 6daed40e266c0872c6fa51b791e95e56a49ea0e7b341533602df43497510e9be
CREATE UNIQUE INDEX inventory_day_unique ON public.inventario_cierres(((to_timestamp(fecha/1000.0) AT TIME ZONE 'America/Argentina/Buenos_Aires')::date));
CREATE FUNCTION public.ganpro_inventory_close(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE a public.animals; price numeric; animals jsonb:='[]'; supplies jsonb; heads int:=0; kg numeric:=0; val numeric:=0; supplies_value numeric;
 ident text; ts bigint:=public.ganpro_now_ms(); previous public.inventario_cierres; result jsonb; income numeric; expense numeric; consumption numeric; sold_kg numeric; bought_kg numeric; reversal_income numeric; reversal_expense numeric; missing_kg boolean; BEGIN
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
  INTO income,expense,sold_kg,bought_kg FROM public.movimientos_financieros m WHERE created_at>previous.fecha AND created_at<=ts AND anulado_en IS NULL;
  SELECT coalesce(sum(-(next->>'monto')::numeric) FILTER(WHERE next->>'tipo'='INGRESO'),0),coalesce(sum(-(next->>'monto')::numeric) FILTER(WHERE next->>'tipo'='GASTO' AND NOT (next->>'es_inventario')::boolean),0)
  INTO reversal_income,reversal_expense FROM public.command_audit WHERE table_name='movimientos_financieros' AND command_audit.previous->>'anulado_en' IS NULL AND next->>'anulado_en' IS NOT NULL AND extract(epoch FROM created_at)*1000>previous.fecha AND (next->>'created_at')::bigint<=previous.fecha;
  income=income+reversal_income;expense=expense+reversal_expense;
  SELECT EXISTS(SELECT 1 FROM public.movimientos_financieros m WHERE m.created_at>previous.fecha AND m.created_at<=ts AND m.categoria IN('COMPRA','VENTA') AND m.kg IS NULL AND m.anulado_en IS NULL) INTO missing_kg;
  SELECT -coalesce(sum(valor),0) INTO consumption FROM public.insumo_movimientos WHERE origen='CONSUMO' AND registrado_en>previous.fecha AND registrado_en<=ts;
  result=jsonb_build_object('desde',previous.fecha,'ingresos',income,'gastos',expense,'consumos',consumption,'variacion_animales',val-previous.valor_animales,
   'produccion_kg',CASE WHEN missing_kg THEN NULL ELSE sold_kg-bought_kg+kg-previous.kg END,'margen',income-expense-consumption+val-previous.valor_animales);
 END IF;
 INSERT INTO public.inventario_cierres(fecha,cabezas,kg,valor_animales,valor_insumos,animales,insumos,resultado,actor_id)
 VALUES(ts,heads,kg,val,supplies_value,animals,supplies,result,auth.uid()) RETURNING id INTO ident;
 RETURN jsonb_build_object('id',ident,'message','Inventario físico y valuación conservados; comparación disponible desde el segundo corte');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_inventory_close(jsonb) FROM PUBLIC;

-- 20261110000035_bank_reconciliation.sql / SHA256 525e19706f330b4eae5b77085d06753211a92e12136e71cf40f39c155a54f170
CREATE FUNCTION public.ganpro_bank_import(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE ident text; item jsonb; amount numeric; total numeric:=0; BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.cuentas_caja WHERE id=d->>'cuenta_id') OR jsonb_typeof(d->'filas')<>'array' OR jsonb_array_length(d->'filas') NOT BETWEEN 1 AND 2000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF (d->>'hasta')::bigint<(d->>'desde')::bigint THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
 FOR item IN SELECT value FROM jsonb_array_elements(d->'filas') LOOP
  IF (item->>'monto') !~ '^-?\d{1,12}(\.\d{1,2})?$' OR nullif(trim(item->>'referencia'),'') IS NULL THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
  amount=(item->>'monto')::numeric;
  IF amount=0 OR (item->>'fecha')::bigint NOT BETWEEN (d->>'desde')::bigint AND (d->>'hasta')::bigint THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
  total=total+amount;
 END LOOP;
 IF (d->>'saldo_inicial')::numeric+total<>(d->>'saldo_final')::numeric THEN RAISE EXCEPTION 'GANPRO_STATEMENT_BALANCE'; END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(d->'filas') x GROUP BY x->>'referencia' HAVING count(*)>1) OR EXISTS(SELECT 1 FROM public.banco_lineas WHERE cuenta_id=d->>'cuenta_id' AND referencia IN(SELECT value->>'referencia' FROM jsonb_array_elements(d->'filas'))) THEN RAISE EXCEPTION 'GANPRO_DUPLICATE_BANK_REF'; END IF;
 INSERT INTO public.banco_extractos(cuenta_id,desde,hasta,saldo_inicial,saldo_final) VALUES(d->>'cuenta_id',(d->>'desde')::bigint,(d->>'hasta')::bigint,(d->>'saldo_inicial')::numeric,(d->>'saldo_final')::numeric) RETURNING id INTO ident;
 INSERT INTO public.banco_lineas(extracto_id,cuenta_id,fecha,referencia,descripcion,monto)
 SELECT ident,d->>'cuenta_id',(x->>'fecha')::bigint,x->>'referencia',x->>'descripcion',(x->>'monto')::numeric FROM jsonb_array_elements(d->'filas') x;
 RETURN jsonb_build_object('id',ident,'message','Extracto importado sin generar cobros ni pagos nuevos');
END $$;
CREATE FUNCTION public.ganpro_bank_match(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE line public.banco_lineas; posting public.asientos_caja; BEGIN
 SELECT * INTO line FROM public.banco_lineas WHERE id=d->>'extracto_id';
 SELECT * INTO posting FROM public.asientos_caja WHERE id=d->>'asiento_id';
 IF line.id IS NULL OR posting.id IS NULL THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 IF line.asiento_id IS NOT NULL OR EXISTS(SELECT 1 FROM public.banco_lineas WHERE asiento_id=posting.id) THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 IF posting.cuenta_id<>line.cuenta_id OR posting.monto<>line.monto THEN RAISE EXCEPTION 'GANPRO_BANK_MISMATCH'; END IF;
 UPDATE public.banco_lineas SET asiento_id=posting.id WHERE id=line.id;
 RETURN jsonb_build_object('message','Movimiento bancario conciliado con su asiento existente');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_bank_import(jsonb),public.ganpro_bank_match(jsonb) FROM PUBLIC;

-- 20261110000036_scenario_atomic.sql / SHA256 f06ef0af8a56d0ecceb46d88c74196ed734ecc6e43029de7f31c2886d1ec6309
CREATE FUNCTION public.ganpro_scenario_save(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE ident text:=coalesce(d->>'id',gen_random_uuid()::text); line jsonb; BEGIN
 IF nullif(trim(d->>'nombre'),'') IS NULL OR d->>'tipo' NOT IN('negocio','peso','plan','cria') THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF d ? 'id' THEN
  UPDATE public.escenarios SET nombre=d->>'nombre',tipo=d->>'tipo',lote_id=d->>'lote_id',supuestos=d->'supuestos',resultado=d->'resultado' WHERE id=ident AND estado<>'CERRADO';
  IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 ELSE INSERT INTO public.escenarios(id,nombre,tipo,lote_id,supuestos,resultado) VALUES(ident,d->>'nombre',d->>'tipo',d->>'lote_id',d->'supuestos',d->'resultado'); END IF;
 IF d ? 'lineas' THEN
  IF jsonb_typeof(d->'lineas')<>'array' OR jsonb_array_length(d->'lineas')>1000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
  DELETE FROM public.escenario_lineas WHERE escenario_id=ident AND movimiento_id IS NULL;
  FOR line IN SELECT value FROM jsonb_array_elements(d->'lineas') LOOP
   IF (line->>'cabezas')::int<=0 OR (line->>'kg')::numeric<0 OR (line->>'precioKg')::numeric<0 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
   INSERT INTO public.escenario_lineas(escenario_id,mes,tipo,categoria,cabezas,kg,precio_kg,monto)
   VALUES(ident,line->>'mes',line->>'tipo',line->>'categoria',(line->>'cabezas')::int,(line->>'kg')::numeric,(line->>'precioKg')::numeric,(line->>'cabezas')::int*(line->>'kg')::numeric*(line->>'precioKg')::numeric);
  END LOOP;
 END IF;
 RETURN jsonb_build_object('id',ident,'message','Escenario y líneas guardados juntos; operaciones reales conservadas');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_scenario_save(jsonb) FROM PUBLIC;

-- 20261110000037_documents.sql / SHA256 25e64bb759b09ed126af20e24c503515c116a1a81dc386aa15481f5420d13b53
-- Supabase Storage is optional only in the isolated PostgreSQL test scaffold.
DO $$ BEGIN IF to_regclass('storage.buckets') IS NOT NULL THEN
 INSERT INTO storage.buckets(id,name,public,file_size_limit,allowed_mime_types) VALUES('comprobantes','comprobantes',false,4194304,ARRAY['application/pdf','image/png','image/jpeg']) ON CONFLICT(id) DO NOTHING;
 EXECUTE $p$CREATE POLICY ganpro_document_upload ON storage.objects FOR INSERT TO authenticated WITH CHECK(bucket_id='comprobantes' AND public.ganpro_rol() IN('admin','campo') AND (storage.foldername(name))[1]=auth.uid()::text)$p$;
 EXECUTE $p$CREATE POLICY ganpro_document_read ON storage.objects FOR SELECT TO authenticated USING(bucket_id='comprobantes' AND public.ganpro_rol() IS NOT NULL AND EXISTS(SELECT 1 FROM public.documentos_comprobantes d WHERE d.path=name))$p$;
 END IF; END $$;
CREATE FUNCTION public.ganpro_document_attach(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE present boolean; ident text; BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.movimientos_financieros WHERE id=d->>'movimiento_id') THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 IF d->>'path' NOT LIKE auth.uid()::text||'/%' OR d->>'sha256' !~ '^[a-f0-9]{64}$' OR nullif(trim(d->>'nombre'),'') IS NULL THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF to_regclass('storage.objects') IS NULL THEN RAISE EXCEPTION 'GANPRO_STORAGE_UNAVAILABLE'; END IF;
 EXECUTE 'SELECT EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id=''comprobantes'' AND name=$1)' INTO present USING d->>'path';
 IF NOT present THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 INSERT INTO public.documentos_comprobantes(movimiento_id,nombre,path,sha256,actor_id) VALUES(d->>'movimiento_id',d->>'nombre',d->>'path',d->>'sha256',auth.uid()) RETURNING id INTO ident;
 RETURN jsonb_build_object('id',ident,'message','Comprobante adjuntado en almacenamiento privado');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_document_attach(jsonb) FROM PUBLIC;

-- 20261110000038_extended_dispatcher.sql / SHA256 0a5bb907ebc8a36a00dc34552518f18e8f867bdf56c70f5adc06ac96bd71b96e
CREATE OR REPLACE FUNCTION public.ganpro_command(p_name text,p_key uuid,p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE cached public.command_receipts; result jsonb; fingerprint text; BEGIN
 PERFORM public.ganpro_lock();
 IF auth.uid() IS NULL OR coalesce(public.ganpro_rol(),'') NOT IN('admin','campo') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF (p_name LIKE 'bank.%' OR p_name='inventory.close') AND public.ganpro_rol()<>'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF p_key IS NULL OR p_data IS NULL OR octet_length(p_data::text)>4000000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 fingerprint=encode(sha256(convert_to(p_name||':'||p_data::text,'UTF8')),'hex');
 SELECT * INTO cached FROM public.command_receipts WHERE id=p_key;
 IF FOUND THEN
  IF cached.actor_id<>auth.uid() OR cached.command<>p_name OR cached.fingerprint<>fingerprint THEN RAISE EXCEPTION 'GANPRO_IDEMPOTENCY_CONFLICT'; END IF;
  RETURN cached.result;
 END IF;
 PERFORM set_config('ganpro.command',p_name,true);PERFORM set_config('ganpro.command_key',p_key::text,true);
 CASE p_name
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
 WHEN 'health.apply' THEN result=public.ganpro_health_apply(p_data);
 WHEN 'batch' THEN result=public.ganpro_apply_batch(p_data);
 ELSE RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END CASE;
 INSERT INTO public.command_receipts(id,actor_id,command,fingerprint,result) VALUES(p_key,auth.uid(),p_name,fingerprint,result);
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_command(text,uuid,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ganpro_command(text,uuid,jsonb) TO authenticated;

-- 20261110000039_management_snapshot.sql / SHA256 5e5b475eaeb85cdab98b7ecf5d301a9a49f898fa0099c61c96e24058c33026da
ALTER TABLE public.insumo_movimientos ADD COLUMN registrado_en bigint NOT NULL DEFAULT public.ganpro_now_ms();
CREATE FUNCTION public.ganpro_management_snapshot() RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE result jsonb:='{}'; t text; key_ text; rows_ jsonb; BEGIN
 IF auth.uid() IS NULL OR public.ganpro_rol() IS NULL THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_lock();
 FOR t,key_ IN SELECT * FROM (VALUES('insumos_campo','insumos'),('insumo_partidas','partidas'),('insumo_movimientos','consumos'),('repro_ciclos','ciclos'),('planes_pastoreo','pastoreo'),('inventario_cierres','cierres'),('banco_lineas','bancos'),('banco_extractos','extractos'),('documentos_comprobantes','documentos')) v LOOP
  EXECUTE format('SELECT coalesce(jsonb_agg(to_jsonb(x)-''path''-''sha256''),''[]'') FROM public.%I x',t) INTO rows_;
  result=result||jsonb_build_object(key_,rows_);
 END LOOP;
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_management_snapshot() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ganpro_management_snapshot() TO authenticated;
-- New private columns must not be overwritten by an old offline client.
CREATE FUNCTION public.ganpro_protect_domain_fields() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
BEGIN
 IF TG_TABLE_NAME='animals' THEN
 IF TG_OP='UPDATE' AND (NEW.madre_id IS DISTINCT FROM OLD.madre_id OR NEW.padre_id IS DISTINCT FROM OLD.padre_id)
 AND coalesce(current_setting('ganpro.command',true),'')<>'repro.stage' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 END IF;
 IF TG_TABLE_NAME='movimientos_financieros' THEN
 IF TG_OP='UPDATE' AND NEW.es_inventario IS DISTINCT FROM OLD.es_inventario
 AND coalesce(current_setting('ganpro.command',true),'')<>'supply.purchase' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER protect_genealogy BEFORE UPDATE ON public.animals FOR EACH ROW EXECUTE FUNCTION public.ganpro_protect_domain_fields();
CREATE TRIGGER protect_inventory_flag BEFORE UPDATE ON public.movimientos_financieros FOR EACH ROW EXECUTE FUNCTION public.ganpro_protect_domain_fields();
REVOKE ALL ON FUNCTION public.ganpro_protect_domain_fields() FROM PUBLIC;

-- 20261110000040_remaining_transactions.sql / SHA256 d234be8ad196614702ea42dfd86e67d6afc66aa1ba4cedd0198466964f02d014
CREATE FUNCTION public.ganpro_config_categories(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE item jsonb; BEGIN
 IF jsonb_typeof(d)<>'array' THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 FOR item IN SELECT value FROM jsonb_array_elements(d) LOOP
  IF (item->>'ev')::numeric<=0 OR (item->>'edad_recategorizacion_meses')::int<=0 OR (item->>'consumo_sal_g_dia')::numeric<0 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
  IF item->>'recategoriza_a' IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.categorias_config WHERE categoria=item->>'recategoriza_a') THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
  UPDATE public.categorias_config SET ev=(item->>'ev')::float8,recategoriza_a=item->>'recategoriza_a',edad_recategorizacion_meses=(item->>'edad_recategorizacion_meses')::int,consumo_sal_g_dia=(item->>'consumo_sal_g_dia')::float8 WHERE categoria=item->>'categoria';
  IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 END LOOP;
 RETURN jsonb_build_object('message','Categorías actualizadas juntas');
END $$;
CREATE FUNCTION public.ganpro_scenario_close(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE start_ bigint:=(d->>'desde')::bigint; end_ bigint:=(d->>'hasta')::bigint; result jsonb; inc numeric; buy numeric; direct numeric; used numeric; sold numeric; heads numeric; qty int; BEGIN
 IF start_ IS NULL OR end_ IS NULL OR end_<start_ THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
 IF (to_timestamp(end_/1000.0) AT TIME ZONE 'America/Argentina/Buenos_Aires')::date>(clock_timestamp() AT TIME ZONE 'America/Argentina/Buenos_Aires')::date THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.lotes WHERE id=d->>'lote_id') THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 SELECT coalesce(sum(monto) FILTER(WHERE tipo='INGRESO'),0),coalesce(sum(monto) FILTER(WHERE categoria='COMPRA'),0),coalesce(sum(monto) FILTER(WHERE tipo='GASTO' AND categoria IN('SANIDAD','NUTRICION','ALQUILER','MANO_OBRA')),0),coalesce(sum(kg) FILTER(WHERE categoria='VENTA'),0),coalesce(sum(cabezas) FILTER(WHERE categoria='VENTA'),0),count(*)
 INTO inc,buy,direct,sold,heads,qty FROM public.movimientos_financieros WHERE lote_id=d->>'lote_id' AND fecha BETWEEN start_ AND end_ AND anulado_en IS NULL AND NOT es_inventario;
 SELECT -coalesce(sum(valor),0) INTO used FROM public.insumo_movimientos WHERE lote_id=d->>'lote_id' AND origen='CONSUMO' AND fecha BETWEEN start_ AND end_;
 result=jsonb_build_object('desde',start_,'hasta',end_,'ingreso',inc,'compra',buy,'costosDirectos',direct+used,'margenBruto',inc-buy-direct-used,'cabezasVendidas',heads,'kgVendidos',sold,'precioVentaKg',inc/nullif(sold,0),'movimientos',qty);
 UPDATE public.escenarios SET estado='CERRADO',lote_id=d->>'lote_id',resultado_real=result WHERE id=d->>'id' AND estado<>'CERRADO';
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 RETURN jsonb_build_object('message','Escenario cerrado con gastos y consumos reales, sin duplicar compras de insumos');
END $$;
CREATE FUNCTION public.ganpro_protect_scenario() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
BEGIN
 IF TG_TABLE_NAME='escenarios' THEN
  IF TG_OP='DELETE' AND (OLD.estado='CERRADO' OR EXISTS(SELECT 1 FROM public.escenario_lineas WHERE escenario_id=OLD.id AND movimiento_id IS NOT NULL)) THEN RAISE EXCEPTION 'GANPRO_REVERSAL_REQUIRED'; END IF;
 ELSE
  IF TG_OP='UPDATE' AND NEW.movimiento_id IS DISTINCT FROM OLD.movimiento_id AND coalesce(current_setting('ganpro.command',true),'') NOT IN('stock.movement','finance.void') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
  IF TG_OP='DELETE' AND OLD.movimiento_id IS NOT NULL THEN RAISE EXCEPTION 'GANPRO_REVERSAL_REQUIRED'; END IF;
 END IF;
 RETURN coalesce(NEW,OLD);
END $$;
CREATE TRIGGER protect_scenario_delete BEFORE DELETE ON public.escenarios FOR EACH ROW EXECUTE FUNCTION public.ganpro_protect_scenario();
CREATE TRIGGER protect_real_line BEFORE UPDATE OR DELETE ON public.escenario_lineas FOR EACH ROW EXECUTE FUNCTION public.ganpro_protect_scenario();
REVOKE ALL ON FUNCTION public.ganpro_config_categories(jsonb),public.ganpro_scenario_close(jsonb),public.ganpro_protect_scenario() FROM PUBLIC;

-- 20261110000041_completed_dispatcher.sql / SHA256 21f214c875efd5efb79b2e1799435bb82b9569e70c763bbb6de3a5c56569b664
CREATE OR REPLACE FUNCTION public.ganpro_command(p_name text,p_key uuid,p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE cached public.command_receipts; result jsonb; fingerprint text; BEGIN
 PERFORM public.ganpro_lock();
 IF auth.uid() IS NULL OR coalesce(public.ganpro_rol(),'') NOT IN('admin','campo') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF (p_name LIKE 'bank.%' OR p_name IN('inventory.close','config.categories')) AND public.ganpro_rol()<>'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF p_key IS NULL OR p_data IS NULL OR octet_length(p_data::text)>4000000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 fingerprint=encode(sha256(convert_to(p_name||':'||p_data::text,'UTF8')),'hex');
 SELECT * INTO cached FROM public.command_receipts WHERE id=p_key;
 IF FOUND THEN
  IF cached.actor_id<>auth.uid() OR cached.command<>p_name OR cached.fingerprint<>fingerprint THEN RAISE EXCEPTION 'GANPRO_IDEMPOTENCY_CONFLICT'; END IF;
  RETURN cached.result;
 END IF;
 PERFORM set_config('ganpro.command',p_name,true);PERFORM set_config('ganpro.command_key',p_key::text,true);
 CASE p_name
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
 WHEN 'health.apply' THEN result=public.ganpro_health_apply(p_data);
 WHEN 'batch' THEN result=public.ganpro_apply_batch(p_data);
 ELSE RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END CASE;
 INSERT INTO public.command_receipts(id,actor_id,command,fingerprint,result) VALUES(p_key,auth.uid(),p_name,fingerprint,result);
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_command(text,uuid,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ganpro_command(text,uuid,jsonb) TO authenticated;

-- 20261110000042_execution_integrity.sql / SHA256 6aec841b842a7788b6622d9ec6351f00848903b95c84e22744bb6232c3b0fef0
CREATE OR REPLACE FUNCTION public.ganpro_stock_movement(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE kind text:=d->>'tipo'; ts bigint:=(d->>'fecha')::bigint; tag text; tags text[];
 a public.animals; ids text[]:='{}'; cat text; sex text; amount jsonb; plan public.escenario_lineas; BEGIN
 PERFORM public.ganpro_assert_open(ts);
 IF kind IS NULL OR kind NOT IN('VENTA','COMPRA','MUERTE','NACIMIENTO','TRASLADO') THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 SELECT array_agg(upper(trim(value))) INTO tags FROM jsonb_array_elements_text(d->'caravanas');
 IF coalesce(cardinality(tags),0)=0 OR cardinality(tags)>1000 OR EXISTS(SELECT 1 FROM unnest(tags) x GROUP BY x HAVING count(*)>1) THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF d->>'lote_destino_id' IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.lotes WHERE id=d->>'lote_destino_id')
 OR d->>'potrero_destino_id' IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.potreros WHERE id=d->>'potrero_destino_id') THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 IF d->>'kg' IS NOT NULL AND (d->>'kg' !~ '^\d{1,9}(\.\d{1,4})?$' OR (d->>'kg')::numeric<=0 OR (d->>'kg')::numeric>9999*cardinality(tags)) THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF kind IN('VENTA','COMPRA') THEN PERFORM public.ganpro_money(d->>'monto'); END IF;
 IF kind='VENTA' AND (d->>'kg' IS NULL OR (d->>'kg')::numeric<=0) THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF d->>'escenario_linea_id' IS NOT NULL THEN
  SELECT * INTO plan FROM public.escenario_lineas WHERE id=d->>'escenario_linea_id';
  IF NOT FOUND OR plan.movimiento_id IS NOT NULL OR plan.tipo<>kind OR plan.cabezas<>cardinality(tags) THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 END IF;
 FOREACH tag IN ARRAY tags LOOP
  IF kind IN('COMPRA','NACIMIENTO') THEN
   sex=coalesce(d->>'sexo','H'); cat=coalesce(d->>'categoria',CASE WHEN sex='M' THEN 'Ternero' ELSE 'Ternera' END);
   IF kind='NACIMIENTO' AND cat NOT IN('Ternero','Ternera') THEN RAISE EXCEPTION 'GANPRO_SEX_CATEGORY'; END IF;
   INSERT INTO public.animals(id_caravana,sexo,categoria,estado,fecha_nacimiento,peso_actual,lote_id,potrero_id)
   VALUES(tag,sex,cat,'ACTIVO',CASE WHEN kind='NACIMIENTO' THEN ts END,
   (d->>'kg')::float8/cardinality(tags),d->>'lote_destino_id',d->>'potrero_destino_id') RETURNING * INTO a;
   INSERT INTO public.eventos(animal_id,tipo,timestamp,notas,dte_numero) VALUES(a.id,kind,ts,d->>'notas',d->>'dte_numero');
   IF a.peso_actual IS NOT NULL THEN INSERT INTO public.eventos(animal_id,tipo,valor,timestamp) VALUES(a.id,'PESAJE',a.peso_actual,ts); END IF;
  ELSE
   SELECT * INTO a FROM public.animals WHERE upper(trim(id_caravana))=tag;
   IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
   IF a.estado<>'ACTIVO' THEN RAISE EXCEPTION 'GANPRO_INACTIVE_ANIMAL'; END IF;
   IF a.fecha_nacimiento>ts OR EXISTS(SELECT 1 FROM public.eventos WHERE animal_id=a.id AND timestamp>ts) OR EXISTS(SELECT 1 FROM public.animal_movements WHERE animal_id=a.id AND fecha>ts) THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
   IF kind='TRASLADO' THEN
    IF d->>'lote_destino_id' IS NULL AND d->>'potrero_destino_id' IS NULL THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
    INSERT INTO public.animal_movements(animal_id,potrero_origen_id,potrero_destino_id,lote_origen_id,lote_destino_id,fecha)
    VALUES(a.id,a.potrero_id,coalesce(d->>'potrero_destino_id',a.potrero_id),a.lote_id,coalesce(d->>'lote_destino_id',a.lote_id),ts);
    UPDATE public.animals SET potrero_id=coalesce(d->>'potrero_destino_id',potrero_id),lote_id=coalesce(d->>'lote_destino_id',lote_id) WHERE id=a.id;
   ELSE
    IF kind='VENTA' AND public.ganpro_animal_withdrawal(a.id,ts) THEN RAISE EXCEPTION 'GANPRO_WITHDRAWAL'; END IF;
    UPDATE public.animals SET estado=CASE WHEN kind='VENTA' THEN 'VENDIDO' ELSE 'MUERTO' END WHERE id=a.id;
    INSERT INTO public.eventos(animal_id,tipo,timestamp,notas,dte_numero) VALUES(a.id,kind,ts,d->>'notas',d->>'dte_numero');
   END IF;
  END IF;
  ids=array_append(ids,a.id);
 END LOOP;
 IF plan.id IS NOT NULL AND EXISTS(SELECT 1 FROM public.animals WHERE id=ANY(ids) AND categoria<>plan.categoria) THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 IF kind IN('VENTA','COMPRA') THEN
  amount=public.ganpro_finance_document(d||jsonb_build_object('tipo',CASE WHEN kind='VENTA' THEN 'INGRESO' ELSE 'GASTO' END,'categoria',kind,
   'descripcion',coalesce(d->>'notas',kind||' '||cardinality(tags)||' cabezas'),'cabezas',cardinality(tags),'animal_ids',to_jsonb(ids),
   'categoria_animal',(SELECT CASE WHEN count(DISTINCT categoria)=1 THEN min(categoria) END FROM public.animals WHERE id=ANY(ids)),
   'lote_id',(SELECT CASE WHEN count(DISTINCT lote_id)=1 THEN min(lote_id) END FROM public.animals WHERE id=ANY(ids))));
  IF kind='VENTA' THEN UPDATE public.animals SET venta_movimiento_id=amount->>'id' WHERE id=ANY(ids);
  ELSE UPDATE public.animals SET compra_movimiento_id=amount->>'id' WHERE id=ANY(ids); END IF;
  IF plan.id IS NOT NULL THEN UPDATE public.escenario_lineas SET movimiento_id=amount->>'id' WHERE id=plan.id; END IF;
 END IF;
 RETURN jsonb_build_object('message',kind||': '||cardinality(tags)||' animales registrados','id',amount->>'id');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_stock_movement(jsonb) FROM PUBLIC;

-- 20261110000043_fixed_records.sql / SHA256 499a3ceb3b704f27e2b7a492a2cf0bc54e87cde6e8e393ab8048787ea6b88c40
CREATE FUNCTION public.ganpro_protect_feeding() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
BEGIN
 IF coalesce(current_setting('ganpro.command',true),'')='nutrition.deliver' THEN RETURN coalesce(NEW,OLD); END IF;
 IF TG_OP='INSERT' THEN
  IF NEW.snapshot_formula IS NOT NULL OR NEW.costo_total IS NOT NULL OR EXISTS(SELECT 1 FROM public.racion_ingredientes i JOIN public.insumos_campo s ON s.suplemento_id=i.suplemento_id WHERE i.racion_id=NEW.racion_id) THEN RAISE EXCEPTION 'GANPRO_MANAGED_STOCK'; END IF;
 ELSIF OLD.snapshot_formula IS NOT NULL AND (TG_OP='DELETE' OR (to_jsonb(NEW)-ARRAY['updated_at','server_updated_at','server_created_at']) IS DISTINCT FROM (to_jsonb(OLD)-ARRAY['updated_at','server_updated_at','server_created_at'])) THEN RAISE EXCEPTION 'GANPRO_REVERSAL_REQUIRED'; END IF;
 RETURN coalesce(NEW,OLD);
END $$;
CREATE TRIGGER protect_feeding BEFORE INSERT OR UPDATE OR DELETE ON public.potrero_feeding_logs FOR EACH ROW EXECUTE FUNCTION public.ganpro_protect_feeding();
REVOKE ALL ON FUNCTION public.ganpro_protect_feeding() FROM PUBLIC;

-- 20261110000044_inventory_receipt_clock.sql / SHA256 331da757fb12df622ce3ecb689d1b392f496c0f929859252571a7326205c201d
-- Logical receipts share the synchronization clock. Transaction-start timestamps can
-- precede a cut despite committing after it; these ticks cannot lose those operations.
ALTER TABLE public.inventario_cierres ADD COLUMN receipt_tick bigint NOT NULL DEFAULT 0;
ALTER TABLE public.command_audit ADD COLUMN recorded_tick bigint NOT NULL DEFAULT 0;
ALTER TABLE public.command_audit ALTER COLUMN recorded_tick SET DEFAULT public.ganpro_next_sync_ms();
ALTER TABLE public.insumo_movimientos ALTER COLUMN registrado_en SET DEFAULT public.ganpro_next_sync_ms();
CREATE OR REPLACE FUNCTION public.ganpro_inventory_close(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE a public.animals; price numeric; animals jsonb:='[]'; supplies jsonb; heads int:=0; kg numeric:=0; val numeric:=0; supplies_value numeric;
 ident text; ts bigint:=public.ganpro_next_sync_ms(); wall_ms bigint:=(extract(epoch FROM clock_timestamp())*1000)::bigint; previous public.inventario_cierres; result jsonb; income numeric; expense numeric; consumption numeric; sold_kg numeric; bought_kg numeric; reversal_income numeric; reversal_expense numeric; missing_kg boolean; BEGIN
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
  INTO income,expense,sold_kg,bought_kg FROM public.movimientos_financieros m WHERE m.server_created_at>previous.receipt_tick AND m.server_created_at<=ts AND anulado_en IS NULL;
  SELECT coalesce(sum(-(next->>'monto')::numeric) FILTER(WHERE next->>'tipo'='INGRESO'),0),coalesce(sum(-(next->>'monto')::numeric) FILTER(WHERE next->>'tipo'='GASTO' AND NOT (next->>'es_inventario')::boolean),0)
  INTO reversal_income,reversal_expense FROM public.command_audit JOIN public.movimientos_financieros original_doc ON original_doc.id=command_audit.record_id WHERE table_name='movimientos_financieros' AND command_audit.previous->>'anulado_en' IS NULL AND next->>'anulado_en' IS NOT NULL AND command_audit.recorded_tick>previous.receipt_tick AND command_audit.recorded_tick<=ts AND original_doc.server_created_at<=previous.receipt_tick;
  income=income+reversal_income;expense=expense+reversal_expense;
  SELECT EXISTS(SELECT 1 FROM public.movimientos_financieros m WHERE m.server_created_at>previous.receipt_tick AND m.server_created_at<=ts AND m.categoria IN('COMPRA','VENTA') AND m.kg IS NULL AND m.anulado_en IS NULL) INTO missing_kg;
  SELECT -coalesce(sum(valor),0) INTO consumption FROM public.insumo_movimientos WHERE origen='CONSUMO' AND registrado_en>previous.receipt_tick AND registrado_en<=ts;
  result=jsonb_build_object('desde',previous.fecha,'ingresos',income,'gastos',expense,'consumos',consumption,'variacion_animales',val-previous.valor_animales,
   'produccion_kg',CASE WHEN missing_kg THEN NULL ELSE sold_kg-bought_kg+kg-previous.kg END,'margen',income-expense-consumption+val-previous.valor_animales);
 END IF;
 INSERT INTO public.inventario_cierres(fecha,receipt_tick,cabezas,kg,valor_animales,valor_insumos,animales,insumos,resultado,actor_id)
 VALUES(wall_ms,ts,heads,kg,val,supplies_value,animals,supplies,result,auth.uid()) RETURNING id INTO ident;
 RETURN jsonb_build_object('id',ident,'message','Inventario físico y valuación conservados; comparación disponible desde el segundo corte');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_inventory_close(jsonb) FROM PUBLIC;

-- 20261111000045_historical_visual_tags.sql / SHA256 2ae08968f4f4524f739553395948c080d11c626674767fc4366aa720dafedc20
DROP INDEX IF EXISTS public.animals_visual_identity;
CREATE UNIQUE INDEX animals_visual_identity ON public.animals(upper(trim(id_caravana))) WHERE estado NOT IN('VENDIDO','MUERTO');
CREATE OR REPLACE FUNCTION public.ganpro_stock_movement(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE kind text:=d->>'tipo'; ts bigint:=(d->>'fecha')::bigint; tag text; tags text[];
 a public.animals; ids text[]:='{}'; cat text; sex text; amount jsonb; plan public.escenario_lineas; BEGIN
 PERFORM public.ganpro_assert_open(ts);
 IF kind IS NULL OR kind NOT IN('VENTA','COMPRA','MUERTE','NACIMIENTO','TRASLADO') THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 SELECT array_agg(upper(trim(value))) INTO tags FROM jsonb_array_elements_text(d->'caravanas');
 IF coalesce(cardinality(tags),0)=0 OR cardinality(tags)>1000 OR EXISTS(SELECT 1 FROM unnest(tags) x GROUP BY x HAVING count(*)>1) THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF d->>'lote_destino_id' IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.lotes WHERE id=d->>'lote_destino_id')
 OR d->>'potrero_destino_id' IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.potreros WHERE id=d->>'potrero_destino_id') THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 IF d->>'kg' IS NOT NULL AND (d->>'kg' !~ '^\d{1,9}(\.\d{1,4})?$' OR (d->>'kg')::numeric<=0 OR (d->>'kg')::numeric>9999*cardinality(tags)) THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF kind IN('VENTA','COMPRA') THEN PERFORM public.ganpro_money(d->>'monto'); END IF;
 IF kind='VENTA' AND (d->>'kg' IS NULL OR (d->>'kg')::numeric<=0) THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF d->>'escenario_linea_id' IS NOT NULL THEN
  SELECT * INTO plan FROM public.escenario_lineas WHERE id=d->>'escenario_linea_id';
  IF NOT FOUND OR plan.movimiento_id IS NOT NULL OR plan.tipo<>kind OR plan.cabezas<>cardinality(tags) THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 END IF;
 FOREACH tag IN ARRAY tags LOOP
  IF kind IN('COMPRA','NACIMIENTO') THEN
   sex=coalesce(d->>'sexo','H'); cat=coalesce(d->>'categoria',CASE WHEN sex='M' THEN 'Ternero' ELSE 'Ternera' END);
   IF kind='NACIMIENTO' AND cat NOT IN('Ternero','Ternera') THEN RAISE EXCEPTION 'GANPRO_SEX_CATEGORY'; END IF;
   INSERT INTO public.animals(id_caravana,sexo,categoria,estado,fecha_nacimiento,peso_actual,lote_id,potrero_id)
   VALUES(tag,sex,cat,'ACTIVO',CASE WHEN kind='NACIMIENTO' THEN ts END,
   (d->>'kg')::float8/cardinality(tags),d->>'lote_destino_id',d->>'potrero_destino_id') RETURNING * INTO a;
   INSERT INTO public.eventos(animal_id,tipo,timestamp,notas,dte_numero) VALUES(a.id,kind,ts,d->>'notas',d->>'dte_numero');
   IF a.peso_actual IS NOT NULL THEN INSERT INTO public.eventos(animal_id,tipo,valor,timestamp) VALUES(a.id,'PESAJE',a.peso_actual,ts); END IF;
  ELSE
   SELECT * INTO a FROM public.animals WHERE upper(trim(id_caravana))=tag AND estado='ACTIVO';
   IF NOT FOUND THEN
    IF EXISTS(SELECT 1 FROM public.animals WHERE upper(trim(id_caravana))=tag) THEN RAISE EXCEPTION 'GANPRO_INACTIVE_ANIMAL'; END IF;
    RAISE EXCEPTION 'GANPRO_NOT_FOUND';
   END IF;
   IF a.estado<>'ACTIVO' THEN RAISE EXCEPTION 'GANPRO_INACTIVE_ANIMAL'; END IF;
   IF a.fecha_nacimiento>ts OR EXISTS(SELECT 1 FROM public.eventos WHERE animal_id=a.id AND timestamp>ts) OR EXISTS(SELECT 1 FROM public.animal_movements WHERE animal_id=a.id AND fecha>ts) THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
   IF kind='TRASLADO' THEN
    IF d->>'lote_destino_id' IS NULL AND d->>'potrero_destino_id' IS NULL THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
    INSERT INTO public.animal_movements(animal_id,potrero_origen_id,potrero_destino_id,lote_origen_id,lote_destino_id,fecha)
    VALUES(a.id,a.potrero_id,coalesce(d->>'potrero_destino_id',a.potrero_id),a.lote_id,coalesce(d->>'lote_destino_id',a.lote_id),ts);
    UPDATE public.animals SET potrero_id=coalesce(d->>'potrero_destino_id',potrero_id),lote_id=coalesce(d->>'lote_destino_id',lote_id) WHERE id=a.id;
   ELSE
    IF kind='VENTA' AND public.ganpro_animal_withdrawal(a.id,ts) THEN RAISE EXCEPTION 'GANPRO_WITHDRAWAL'; END IF;
    UPDATE public.animals SET estado=CASE WHEN kind='VENTA' THEN 'VENDIDO' ELSE 'MUERTO' END WHERE id=a.id;
    INSERT INTO public.eventos(animal_id,tipo,timestamp,notas,dte_numero) VALUES(a.id,kind,ts,d->>'notas',d->>'dte_numero');
   END IF;
  END IF;
  ids=array_append(ids,a.id);
 END LOOP;
 IF plan.id IS NOT NULL AND EXISTS(SELECT 1 FROM public.animals WHERE id=ANY(ids) AND categoria<>plan.categoria) THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 IF kind IN('VENTA','COMPRA') THEN
  amount=public.ganpro_finance_document(d||jsonb_build_object('tipo',CASE WHEN kind='VENTA' THEN 'INGRESO' ELSE 'GASTO' END,'categoria',kind,
   'descripcion',coalesce(d->>'notas',kind||' '||cardinality(tags)||' cabezas'),'cabezas',cardinality(tags),'animal_ids',to_jsonb(ids),
   'categoria_animal',(SELECT CASE WHEN count(DISTINCT categoria)=1 THEN min(categoria) END FROM public.animals WHERE id=ANY(ids)),
   'lote_id',(SELECT CASE WHEN count(DISTINCT lote_id)=1 THEN min(lote_id) END FROM public.animals WHERE id=ANY(ids))));
  IF kind='VENTA' THEN UPDATE public.animals SET venta_movimiento_id=amount->>'id' WHERE id=ANY(ids);
  ELSE UPDATE public.animals SET compra_movimiento_id=amount->>'id' WHERE id=ANY(ids); END IF;
  IF plan.id IS NOT NULL THEN UPDATE public.escenario_lineas SET movimiento_id=amount->>'id' WHERE id=plan.id; END IF;
 END IF;
 RETURN jsonb_build_object('message',kind||': '||cardinality(tags)||' animales registrados','id',amount->>'id');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_stock_movement(jsonb) FROM PUBLIC;

-- 20261111000046_unambiguous_tag_lookups.sql / SHA256 89cea030a7279dce80478e836f4cf23e75a71fb3536e00eea039377215d2e043
CREATE OR REPLACE FUNCTION public.ganpro_stock_import(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE item jsonb; a public.animals; aid text; bid text; nuevos int:=0; pesadas int:=0; ts bigint; BEGIN
 IF jsonb_typeof(d->'filas')<>'array' OR jsonb_array_length(d->'filas')>2000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(d->'filas') x WHERE nullif(x->>'caravana','') IS NOT NULL GROUP BY upper(trim(x->>'caravana')) HAVING count(*)>1)
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(d->'filas') x WHERE nullif(x->>'rfid','') IS NOT NULL GROUP BY trim(x->>'rfid') HAVING count(*)>1) THEN RAISE EXCEPTION 'GANPRO_DUPLICATE_TAG'; END IF;
 FOR item IN SELECT value FROM jsonb_array_elements(d->'filas') LOOP
  aid=NULL; bid=NULL;
  SELECT id INTO aid FROM public.animals WHERE trim(rfid)=nullif(trim(item->>'rfid'),'');
  SELECT id INTO bid FROM public.animals WHERE upper(trim(id_caravana))=upper(trim(item->>'caravana')) AND estado NOT IN('VENDIDO','MUERTO');
  IF aid IS NOT NULL AND bid IS NOT NULL AND aid<>bid THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
  aid=coalesce(aid,bid); ts=coalesce((item->>'fecha')::bigint,public.ganpro_now_ms());
  IF ts>public.ganpro_now_ms()+86400000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
  IF aid IS NULL THEN
   IF EXISTS(SELECT 1 FROM public.animals WHERE upper(trim(id_caravana))=upper(trim(item->>'caravana'))) THEN RAISE EXCEPTION 'GANPRO_REUSED_TAG_REVIEW'; END IF;
   aid=gen_random_uuid()::text;
   INSERT INTO public.animals(id,id_caravana,rfid,sexo,categoria,raza,peso_actual,lote_id,potrero_id)
   VALUES(aid,coalesce(nullif(item->>'caravana',''),'RFID-'||(item->>'rfid')),nullif(item->>'rfid',''),
    coalesce(item->>'sexo',d->>'sexo'),coalesce(item->>'categoria',d->>'categoria'),item->>'raza',(item->>'peso')::float8,d->>'lote_id',d->>'potrero_id');
   nuevos=nuevos+1;
  ELSE
   SELECT * INTO a FROM public.animals WHERE id=aid;
   IF nullif(item->>'rfid','') IS NOT NULL AND a.rfid IS NOT NULL AND trim(a.rfid)<>trim(item->>'rfid') THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
   IF a.estado<>'ACTIVO' THEN RAISE EXCEPTION 'GANPRO_INACTIVE_ANIMAL'; END IF;
   IF EXISTS(SELECT 1 FROM public.eventos WHERE animal_id=aid AND tipo='PESAJE' AND timestamp>ts) THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
   IF item->>'peso' IS NOT NULL THEN UPDATE public.animals SET peso_actual=(item->>'peso')::float8 WHERE id=aid; END IF;
  END IF;
  IF item->>'peso' IS NOT NULL THEN
   INSERT INTO public.eventos(animal_id,tipo,valor,timestamp) VALUES(aid,'PESAJE',(item->>'peso')::float8,ts); pesadas=pesadas+1;
  END IF;
 END LOOP;
 RETURN jsonb_build_object('message',nuevos||' animales nuevos, '||pesadas||' pesadas registradas');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_stock_import(jsonb) FROM PUBLIC;
CREATE OR REPLACE FUNCTION public.ganpro_repro_stage(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE cycle public.repro_ciclos; mother public.animals; calf public.animals; ts bigint:=(d->>'fecha')::bigint; weight numeric:=(d->>'peso')::numeric; BEGIN
 PERFORM public.ganpro_assert_open(ts);
 SELECT * INTO cycle FROM public.repro_ciclos WHERE id=d->>'id';
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 IF ts<coalesce(cycle.fecha_destete,cycle.fecha_parto,cycle.fecha_tacto,cycle.fecha_servicio) THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
 SELECT * INTO mother FROM public.animals WHERE id=cycle.madre_id;
 IF d->>'etapa'='TACTO' THEN
  IF cycle.estado<>'SERVIDA' OR d->>'resultado' NOT IN('PRENADA','VACIA') THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
  UPDATE public.repro_ciclos SET estado=d->>'resultado',fecha_tacto=ts WHERE id=cycle.id;
  INSERT INTO public.eventos(animal_id,tipo,timestamp,notas) VALUES(mother.id,'TACTO',ts,CASE WHEN d->>'resultado'='PRENADA' THEN 'tacto:prenada' ELSE 'tacto:vacia' END);
 ELSIF d->>'etapa'='PARTO' THEN
  IF cycle.estado<>'PRENADA' OR mother.estado<>'ACTIVO' OR weight IS NULL OR weight<=0 OR d->>'sexo' NOT IN('M','H') THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
  SELECT lote_id,potrero_id INTO mother.lote_id,mother.potrero_id FROM public.ganpro_animals_at(ts) WHERE id=mother.id;
  PERFORM public.ganpro_stock_movement(jsonb_build_object('tipo','NACIMIENTO','fecha',ts,'caravanas',jsonb_build_array(d->>'caravana'),'sexo',d->>'sexo','categoria',CASE WHEN d->>'sexo'='M' THEN 'Ternero' ELSE 'Ternera' END,'kg',weight,'lote_destino_id',mother.lote_id,'potrero_destino_id',mother.potrero_id));
  SELECT * INTO calf FROM public.animals WHERE id_caravana=upper(trim(d->>'caravana')) AND estado='ACTIVO';
  UPDATE public.animals SET madre_id=mother.id,padre_id=cycle.padre_id WHERE id=calf.id;
  UPDATE public.repro_ciclos SET estado='PARIDA',fecha_parto=ts,ternero_id=calf.id WHERE id=cycle.id;
  INSERT INTO public.eventos(animal_id,tipo,timestamp,notas) VALUES(mother.id,'PARTO',ts,'Cría: '||calf.id_caravana);
 ELSIF d->>'etapa'='PERDIDA' THEN
  IF cycle.estado NOT IN('SERVIDA','PRENADA','PARIDA') OR (cycle.ternero_id IS NOT NULL AND EXISTS(SELECT 1 FROM public.animals WHERE id=cycle.ternero_id AND estado='ACTIVO')) THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
  UPDATE public.repro_ciclos SET estado='PERDIDA' WHERE id=cycle.id;
  INSERT INTO public.eventos(animal_id,tipo,timestamp,notas) VALUES(mother.id,'PERDIDA_REPRODUCTIVA',ts,'Cierre de ciclo por pérdida');
 ELSIF d->>'etapa'='DESTETE' THEN
  IF cycle.estado<>'PARIDA' OR weight IS NULL OR weight<=0 OR weight>9999 THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
  SELECT * INTO calf FROM public.animals WHERE id=cycle.ternero_id AND estado='ACTIVO';
  IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_INACTIVE_ANIMAL'; END IF;
  IF EXISTS(SELECT 1 FROM public.eventos WHERE animal_id=calf.id AND timestamp>ts) THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
  INSERT INTO public.eventos(animal_id,tipo,timestamp,valor,notas) VALUES(calf.id,'DESTETE',ts,weight,'Madre: '||mother.id_caravana),(calf.id,'PESAJE',ts,weight,'Pesada de destete');
  UPDATE public.animals SET peso_actual=weight WHERE id=calf.id;
  UPDATE public.repro_ciclos SET estado='DESTETADA',fecha_destete=ts,peso_destete=weight WHERE id=cycle.id;
 ELSE RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 RETURN jsonb_build_object('message','Etapa, genealogía y stock actualizados juntos');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_repro_stage(jsonb) FROM PUBLIC;

-- 20261111000047_reactivation_identity_guard.sql / SHA256 afc87ee5a7438ec22a610aae191ea530d708263455917dabee6dbd3de1785b29
CREATE OR REPLACE FUNCTION public.ganpro_finance_void(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE doc public.movimientos_financieros; a public.animals; ident text; ts bigint:=(d->>'fecha')::bigint; BEGIN
 PERFORM public.ganpro_assert_open(ts);
 SELECT * INTO doc FROM public.movimientos_financieros WHERE id=d->>'id' AND ledger_version=1 AND anulado_en IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 PERFORM public.ganpro_assert_open(coalesce(doc.adopcion_fecha,doc.fecha));
 IF doc.categoria IN('VENTA','COMPRA') AND coalesce(cardinality(doc.animal_ids),0)=0 THEN RAISE EXCEPTION 'GANPRO_REVERSAL_REQUIRED'; END IF;
 IF ts<coalesce(doc.adopcion_fecha,doc.fecha) OR EXISTS(SELECT 1 FROM public.asientos_caja WHERE movimiento_id=doc.id AND fecha>ts) THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
 IF public.ganpro_paid(doc.id)<>0 OR nullif(trim(d->>'motivo'),'') IS NULL THEN RAISE EXCEPTION 'GANPRO_REVERSAL_REQUIRED'; END IF;
 FOREACH ident IN ARRAY coalesce(doc.animal_ids,'{}') LOOP
  SELECT * INTO a FROM public.animals WHERE id=ident;
  IF NOT FOUND OR (doc.categoria='VENTA' AND (a.estado<>'VENDIDO' OR a.venta_movimiento_id IS DISTINCT FROM doc.id)) OR (doc.categoria='COMPRA' AND (a.estado<>'ACTIVO' OR a.compra_movimiento_id IS DISTINCT FROM doc.id)) THEN RAISE EXCEPTION 'GANPRO_REVERSAL_REQUIRED'; END IF;
  IF doc.categoria='VENTA' AND EXISTS(SELECT 1 FROM public.animals other WHERE other.id<>a.id AND upper(trim(other.id_caravana))=upper(trim(a.id_caravana)) AND other.estado NOT IN('VENDIDO','MUERTO')) THEN RAISE EXCEPTION 'GANPRO_TAG_REUSE_CONFLICT'; END IF;
  IF doc.categoria='COMPRA' THEN
   -- Retain identity and history: an annulled purchase is an exit, not a DELETE.
   UPDATE public.animals SET estado='DESCARTE',compra_movimiento_id=NULL WHERE id=a.id;
  ELSE UPDATE public.animals SET estado='ACTIVO',venta_movimiento_id=NULL WHERE id=a.id; END IF;
  INSERT INTO public.eventos(animal_id,tipo,timestamp,valor,notas) VALUES(a.id,'ANULACION',ts,CASE WHEN doc.categoria='VENTA' THEN 1 ELSE -1 END,'Reversión de comprobante '||doc.id||': '||(d->>'motivo'));
 END LOOP;
 UPDATE public.movimientos_financieros SET anulado_en=ts WHERE id=doc.id;
 UPDATE public.escenario_lineas SET movimiento_id=NULL WHERE movimiento_id=doc.id;
 RETURN jsonb_build_object('message','Comprobante anulado con historial');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_finance_void(jsonb) FROM PUBLIC;

-- 20261111000048_generic_stock.sql / SHA256 41ed23b77d15785da12cab989e0e9bf1a225b2142b838987ee944a8b62bdc0a8
ALTER TABLE public.animals ADD COLUMN visual_pendiente boolean NOT NULL DEFAULT false;
CREATE FUNCTION public.ganpro_pending_visual(a public.animals) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$
 SELECT a.visual_pendiente OR a.id_caravana ~* '^SIN-CARAVANA-[a-z0-9-]{12,64}$' OR (a.rfid IS NOT NULL AND a.id_caravana IN(a.rfid,'RFID-'||a.rfid))
$$;
CREATE FUNCTION public.ganpro_stamp_identity() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 NEW.visual_pendiente=NEW.id_caravana ~* '^SIN-CARAVANA-[a-z0-9-]{12,64}$' OR coalesce(NEW.id_caravana IN(NEW.rfid,'RFID-'||NEW.rfid),false);
 RETURN NEW;
END $$;
CREATE TRIGGER stamp_identity BEFORE INSERT OR UPDATE ON public.animals FOR EACH ROW EXECUTE FUNCTION public.ganpro_stamp_identity();
ALTER FUNCTION public.ganpro_stock_save(jsonb) RENAME TO ganpro_stock_save_v47;
CREATE FUNCTION public.ganpro_stock_save(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE previous public.animals; visual text:=nullif(trim(d->>'id_caravana'),''); result jsonb; BEGIN
 IF d->>'id' IS NOT NULL THEN SELECT * INTO previous FROM public.animals WHERE id=d->>'id'; END IF;
 IF visual IS NULL THEN
  IF previous.id IS NOT NULL AND NOT public.ganpro_pending_visual(previous) AND previous.id_caravana IS DISTINCT FROM d->>'rfid' THEN RAISE EXCEPTION 'GANPRO_VISUAL_REQUIRED'; END IF;
  visual=coalesce(previous.id_caravana,'SIN-CARAVANA-'||gen_random_uuid()::text);
 ELSIF visual ~* '^SIN-CARAVANA-' AND visual IS DISTINCT FROM previous.id_caravana THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 result=public.ganpro_stock_save_v47(d||jsonb_build_object('id_caravana',visual));
 IF previous.id IS NOT NULL AND (upper(trim(previous.id_caravana))<>upper(trim(visual)) OR previous.rfid IS DISTINCT FROM nullif(d->>'rfid','')) THEN
  INSERT INTO public.eventos(animal_id,tipo,timestamp,notas) VALUES(previous.id,'IDENTIFICACION',public.ganpro_now_ms(),'Identificación actualizada conservando la ficha y su historial');
 END IF;
 RETURN result;
END $$;
CREATE FUNCTION public.ganpro_stock_generic(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE n int:=(d->>'cantidad')::int; i int; BEGIN
 IF n IS NULL OR n NOT BETWEEN 1 AND 500 OR d ? 'id' OR d ? 'rfid' OR d ? 'id_caravana' THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 FOR i IN 1..n LOOP PERFORM public.ganpro_stock_save(d-'cantidad'); END LOOP;
 RETURN jsonb_build_object('message',n||' animales sin caravana incorporados al stock inicial');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_stock_save_v47(jsonb),public.ganpro_stock_save(jsonb),public.ganpro_stock_generic(jsonb),public.ganpro_pending_visual(public.animals),public.ganpro_stamp_identity() FROM PUBLIC;

-- 20261111000049_stock_readings.sql / SHA256 3c2a56fd3ca6cb6f8c59f710a64a50883dc2d1031cef5a4cbf70e09465b7d54f
CREATE FUNCTION public.ganpro_stock_readings(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE r jsonb; a public.animals; eid text; visual text; data_ jsonb; ts bigint; created_ int:=0; linked_ int:=0; known_ int:=0; result jsonb; BEGIN
 IF jsonb_typeof(d->'lecturas')<>'array' OR jsonb_array_length(d->'lecturas') NOT BETWEEN 1 AND 500 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(d->'lecturas') x GROUP BY upper(trim(x->>'rfid')) HAVING count(*)>1) THEN RAISE EXCEPTION 'GANPRO_DUPLICATE_TAG'; END IF;
 FOR r IN SELECT value FROM jsonb_array_elements(d->'lecturas') LOOP
  a=NULL;eid=upper(trim(r->>'rfid'));visual=nullif(trim(r->>'visual'),'');ts=(r->>'captured_at')::bigint;
  IF eid IS NULL OR eid !~ '^[A-Z0-9-]{6,24}$' OR ts IS NULL OR ts<=0 OR ts>public.ganpro_now_ms()+60000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
  SELECT * INTO a FROM public.animals WHERE trim(rfid)=eid;
  IF a.id IS NULL THEN SELECT * INTO a FROM public.animals WHERE upper(trim(id_caravana))=eid AND rfid IS NULL AND estado='ACTIVO'; END IF;
  IF a.id IS NOT NULL THEN
   IF a.estado<>'ACTIVO' THEN RAISE EXCEPTION 'GANPRO_INACTIVE_ANIMAL'; END IF;
   IF r->>'animal_id' IS NOT NULL AND r->>'animal_id'<>a.id THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
   known_=known_+1;
  ELSIF r->>'animal_id' IS NOT NULL THEN
   SELECT * INTO a FROM public.animals WHERE id=r->>'animal_id' AND estado='ACTIVO' AND rfid IS NULL;
   IF NOT FOUND OR NOT public.ganpro_pending_visual(a) THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
   linked_=linked_+1;
  ELSE
   IF visual IS NOT NULL AND EXISTS(SELECT 1 FROM public.animals WHERE upper(trim(id_caravana))=upper(visual) AND estado NOT IN('VENDIDO','MUERTO')) THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
   created_=created_+1;
  END IF;
  IF a.id IS NOT NULL THEN
   IF r ? 'expected_version' AND (r->>'expected_version')::bigint<>a.server_updated_at THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
   IF NOT r ? 'expected_version' AND (r->>'animal_id' IS NOT NULL OR r->>'peso' IS NOT NULL OR visual IS NOT NULL) THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
   IF r->>'peso' IS NOT NULL AND EXISTS(SELECT 1 FROM public.eventos WHERE animal_id=a.id AND tipo='PESAJE' AND timestamp>ts) THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
   data_=to_jsonb(a)||jsonb_build_object('expected_version',a.server_updated_at,'rfid',eid,'id_caravana',coalesce(visual,a.id_caravana),'peso_actual',a.peso_actual);
  ELSE
   data_=(d-'lecturas')||jsonb_build_object('rfid',eid,'id_caravana',visual,'peso_actual',NULL);
  END IF;
  IF a.fecha_nacimiento>ts THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
  result=public.ganpro_stock_save(data_);
  IF r->>'peso' IS NOT NULL THEN
   IF (r->>'peso')::numeric<=0 OR (r->>'peso')::numeric>9999 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
   UPDATE public.animals SET peso_actual=(r->>'peso')::numeric WHERE id=result->>'id';
   INSERT INTO public.eventos(animal_id,tipo,valor,timestamp) VALUES(result->>'id','PESAJE',(r->>'peso')::numeric,ts);
  END IF;
 END LOOP;
 RETURN jsonb_build_object('message',created_||' nuevos · '||linked_||' vinculados a pendientes · '||known_||' ya registrados. Sesión confirmada completa.');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_stock_readings(jsonb) FROM PUBLIC;

-- 20261111000050_stock_intake_dispatcher.sql / SHA256 3a4af3daccdec24dfe8c28c71f5612942b784367d20678fe4fc39f6c3145b2c7
CREATE OR REPLACE FUNCTION public.ganpro_command(p_name text,p_key uuid,p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE cached public.command_receipts; result jsonb; fingerprint text; BEGIN
 PERFORM public.ganpro_lock();
 IF auth.uid() IS NULL OR coalesce(public.ganpro_rol(),'') NOT IN('admin','campo') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF (p_name LIKE 'bank.%' OR p_name IN('inventory.close','config.categories')) AND public.ganpro_rol()<>'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF p_key IS NULL OR p_data IS NULL OR octet_length(p_data::text)>4000000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 fingerprint=encode(sha256(convert_to(p_name||':'||p_data::text,'UTF8')),'hex');
 SELECT * INTO cached FROM public.command_receipts WHERE id=p_key;
 IF FOUND THEN
  IF cached.actor_id<>auth.uid() OR cached.command<>p_name OR cached.fingerprint<>fingerprint THEN RAISE EXCEPTION 'GANPRO_IDEMPOTENCY_CONFLICT'; END IF;
  RETURN cached.result;
 END IF;
 PERFORM set_config('ganpro.command',p_name,true);PERFORM set_config('ganpro.command_key',p_key::text,true);
 CASE p_name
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
 WHEN 'health.apply' THEN result=public.ganpro_health_apply(p_data);
 WHEN 'batch' THEN result=public.ganpro_apply_batch(p_data);
 ELSE RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END CASE;
 INSERT INTO public.command_receipts(id,actor_id,command,fingerprint,result) VALUES(p_key,auth.uid(),p_name,fingerprint,result);
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_command(text,uuid,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ganpro_command(text,uuid,jsonb) TO authenticated;

-- 20261111000051_commercial_details.sql / SHA256 d329debe4765d22638a079e919e60bafb78c72d524f5c19eb3198493d9469bdf
ALTER TABLE public.movimientos_financieros ADD COLUMN modalidad_precio text CHECK(modalidad_precio IN('KG','CABEZA')),
 ADD COLUMN precio_unitario numeric(16,2),ADD COLUMN detalle_categorias jsonb;
CREATE OR REPLACE FUNCTION public.ganpro_stock_movement(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE kind text:=d->>'tipo'; ts bigint:=(d->>'fecha')::bigint; tag text; tags text[];
 a public.animals; ids text[]:='{}'; cat text; sex text; amount jsonb; plan public.escenario_lineas; BEGIN
 PERFORM public.ganpro_assert_open(ts);
 IF kind IS NULL OR kind NOT IN('VENTA','COMPRA','MUERTE','NACIMIENTO','TRASLADO') THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 SELECT array_agg(upper(trim(value))) INTO tags FROM jsonb_array_elements_text(d->'caravanas');
 IF coalesce(cardinality(tags),0)=0 OR cardinality(tags)>1000 OR EXISTS(SELECT 1 FROM unnest(tags) x GROUP BY x HAVING count(*)>1) THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF d->>'lote_destino_id' IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.lotes WHERE id=d->>'lote_destino_id')
 OR d->>'potrero_destino_id' IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.potreros WHERE id=d->>'potrero_destino_id') THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 IF d->>'kg' IS NOT NULL AND (d->>'kg' !~ '^\d{1,9}(\.\d{1,4})?$' OR (d->>'kg')::numeric<=0 OR (d->>'kg')::numeric>9999*cardinality(tags)) THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF kind IN('VENTA','COMPRA') THEN PERFORM public.ganpro_money(d->>'monto'); END IF;
 IF kind='VENTA' AND coalesce(d->>'modalidad_precio','KG')<>'CABEZA' AND (d->>'kg' IS NULL OR (d->>'kg')::numeric<=0) THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF d->>'escenario_linea_id' IS NOT NULL THEN
  SELECT * INTO plan FROM public.escenario_lineas WHERE id=d->>'escenario_linea_id';
  IF NOT FOUND OR plan.movimiento_id IS NOT NULL OR plan.tipo<>kind OR plan.cabezas<>cardinality(tags) THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 END IF;
 FOREACH tag IN ARRAY tags LOOP
  IF kind IN('COMPRA','NACIMIENTO') THEN
   sex=coalesce(d->>'sexo','H'); cat=coalesce(d->>'categoria',CASE WHEN sex='M' THEN 'Ternero' ELSE 'Ternera' END);
   IF kind='NACIMIENTO' AND cat NOT IN('Ternero','Ternera') THEN RAISE EXCEPTION 'GANPRO_SEX_CATEGORY'; END IF;
   INSERT INTO public.animals(id_caravana,sexo,categoria,estado,fecha_nacimiento,peso_actual,lote_id,potrero_id)
   VALUES(tag,sex,cat,'ACTIVO',CASE WHEN kind='NACIMIENTO' THEN ts END,
   (d->>'kg')::float8/cardinality(tags),d->>'lote_destino_id',d->>'potrero_destino_id') RETURNING * INTO a;
   INSERT INTO public.eventos(animal_id,tipo,timestamp,notas,dte_numero) VALUES(a.id,kind,ts,d->>'notas',d->>'dte_numero');
   IF a.peso_actual IS NOT NULL THEN INSERT INTO public.eventos(animal_id,tipo,valor,timestamp) VALUES(a.id,'PESAJE',a.peso_actual,ts); END IF;
  ELSE
   SELECT * INTO a FROM public.animals WHERE upper(trim(id_caravana))=tag AND estado='ACTIVO';
   IF NOT FOUND THEN
    IF EXISTS(SELECT 1 FROM public.animals WHERE upper(trim(id_caravana))=tag) THEN RAISE EXCEPTION 'GANPRO_INACTIVE_ANIMAL'; END IF;
    RAISE EXCEPTION 'GANPRO_NOT_FOUND';
   END IF;
   IF a.estado<>'ACTIVO' THEN RAISE EXCEPTION 'GANPRO_INACTIVE_ANIMAL'; END IF;
   IF a.fecha_nacimiento>ts OR EXISTS(SELECT 1 FROM public.eventos WHERE animal_id=a.id AND timestamp>ts) OR EXISTS(SELECT 1 FROM public.animal_movements WHERE animal_id=a.id AND fecha>ts) THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
   IF kind='TRASLADO' THEN
    IF d->>'lote_destino_id' IS NULL AND d->>'potrero_destino_id' IS NULL THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
    INSERT INTO public.animal_movements(animal_id,potrero_origen_id,potrero_destino_id,lote_origen_id,lote_destino_id,fecha)
    VALUES(a.id,a.potrero_id,coalesce(d->>'potrero_destino_id',a.potrero_id),a.lote_id,coalesce(d->>'lote_destino_id',a.lote_id),ts);
    UPDATE public.animals SET potrero_id=coalesce(d->>'potrero_destino_id',potrero_id),lote_id=coalesce(d->>'lote_destino_id',lote_id) WHERE id=a.id;
   ELSE
    IF kind='VENTA' AND public.ganpro_animal_withdrawal(a.id,ts) THEN RAISE EXCEPTION 'GANPRO_WITHDRAWAL'; END IF;
    UPDATE public.animals SET estado=CASE WHEN kind='VENTA' THEN 'VENDIDO' ELSE 'MUERTO' END WHERE id=a.id;
    INSERT INTO public.eventos(animal_id,tipo,timestamp,notas,dte_numero) VALUES(a.id,kind,ts,d->>'notas',d->>'dte_numero');
   END IF;
  END IF;
  ids=array_append(ids,a.id);
 END LOOP;
 IF plan.id IS NOT NULL AND EXISTS(SELECT 1 FROM public.animals WHERE id=ANY(ids) AND categoria<>plan.categoria) THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 IF kind IN('VENTA','COMPRA') THEN
  amount=public.ganpro_finance_document(d||jsonb_build_object('tipo',CASE WHEN kind='VENTA' THEN 'INGRESO' ELSE 'GASTO' END,'categoria',kind,
   'descripcion',coalesce(d->>'notas',kind||' '||cardinality(tags)||' cabezas'),'cabezas',cardinality(tags),'animal_ids',to_jsonb(ids),
   'categoria_animal',(SELECT CASE WHEN count(DISTINCT categoria)=1 THEN min(categoria) END FROM public.animals WHERE id=ANY(ids)),
   'lote_id',(SELECT CASE WHEN count(DISTINCT lote_id)=1 THEN min(lote_id) END FROM public.animals WHERE id=ANY(ids))));
  IF kind='VENTA' THEN UPDATE public.animals SET venta_movimiento_id=amount->>'id' WHERE id=ANY(ids);
  ELSE UPDATE public.animals SET compra_movimiento_id=amount->>'id' WHERE id=ANY(ids); END IF;
  IF plan.id IS NOT NULL THEN UPDATE public.escenario_lineas SET movimiento_id=amount->>'id' WHERE id=plan.id; END IF;
 END IF;
 RETURN jsonb_build_object('message',kind||': '||cardinality(tags)||' animales registrados','id',amount->>'id');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_stock_movement(jsonb) FROM PUBLIC;

-- 20261111000052_optional_trade_metadata.sql / SHA256 ead580e7c3084166add7a3f37f9c3113f86e10e295ef0ac636ea964b7e54593e
CREATE OR REPLACE FUNCTION public.ganpro_finance_document(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE ident text; ts bigint:=(d->>'fecha')::bigint; amount numeric:=public.ganpro_money(d->>'monto'); BEGIN
 PERFORM public.ganpro_assert_open(ts);
 IF d->>'tipo' NOT IN('GASTO','INGRESO') OR nullif(trim(d->>'categoria'),'') IS NULL THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF coalesce((d->>'vencimiento')::bigint,ts)<ts THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
 IF d->>'categoria' IN('VENTA','COMPRA') AND current_setting('ganpro.command',true)<>'stock.movement' THEN RAISE EXCEPTION 'GANPRO_PLAN_REQUIRES_STOCK'; END IF;
 IF d->>'lote_id' IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.lotes WHERE id=d->>'lote_id') THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 INSERT INTO public.movimientos_financieros(tipo,categoria,lote_id,monto,fecha,descripcion,comprobante,dte_numero,cabezas,kg,categoria_animal,renspa_destino,dte_estado,cobrado,ledger_version,vencimiento,contraparte,centro_costo,animal_ids,modalidad_precio,precio_unitario,detalle_categorias)
 VALUES(d->>'tipo',d->>'categoria',d->>'lote_id',amount,ts,d->>'descripcion',d->>'comprobante',d->>'dte_numero',(d->>'cabezas')::int,(d->>'kg')::float8,d->>'categoria_animal',d->>'renspa_destino',CASE WHEN d->>'dte_numero' IS NOT NULL THEN 'EMITIDO' END,false,1,
 coalesce((d->>'vencimiento')::bigint,ts),d->>'contraparte',d->>'centro_costo',ARRAY(SELECT jsonb_array_elements_text(coalesce(d->'animal_ids','[]'))),d->>'modalidad_precio',(d->>'precio_unitario')::numeric,d->'detalle_categorias') RETURNING id INTO ident;
 IF d->>'pagado' IS NOT NULL THEN
  PERFORM public.ganpro_finance_settle(jsonb_build_object('movimiento_id',ident,'cuenta_id',d->>'cuenta_id','monto',d->>'pagado','fecha',ts));
 END IF;
 RETURN jsonb_build_object('id',ident,'message','Comprobante registrado');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_finance_document(jsonb) FROM PUBLIC;

-- 20261111000053_trade_selection.sql / SHA256 2c3326d6e9a50de4d29892de9aaf90b5688fe91565ceb386a6693d22e30f7825
ALTER FUNCTION public.ganpro_stock_movement(jsonb) RENAME TO ganpro_stock_movement_v50;
CREATE FUNCTION public.ganpro_stock_movement(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE tags jsonb; ids text[]; n int; price numeric; total numeric; details jsonb; BEGIN
 IF d ? 'animal_ids' THEN
  IF jsonb_typeof(d->'animal_ids')<>'array' THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
  SELECT array_agg(value) INTO ids FROM jsonb_array_elements_text(d->'animal_ids');
  IF coalesce(cardinality(ids),0)=0 OR cardinality(ids)>1000 OR EXISTS(SELECT 1 FROM unnest(ids) x GROUP BY x HAVING count(*)>1) THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
  SELECT jsonb_agg(id_caravana) INTO tags FROM public.animals WHERE id=ANY(ids) AND estado='ACTIVO';
  IF coalesce(jsonb_array_length(tags),0)<>cardinality(ids) THEN RAISE EXCEPTION 'GANPRO_INACTIVE_ANIMAL'; END IF;
  d=d||jsonb_build_object('caravanas',tags);
 ELSIF d->>'tipo' IN('COMPRA','NACIMIENTO') AND coalesce(jsonb_array_length(d->'caravanas'),0)=0 THEN
  n=(d->>'cantidad')::int;
  IF n IS NULL OR n NOT BETWEEN 1 AND 500 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
  SELECT jsonb_agg('SIN-CARAVANA-'||gen_random_uuid()::text) INTO tags FROM generate_series(1,n);
  d=d||jsonb_build_object('caravanas',tags);
 END IF;
 n=jsonb_array_length(d->'caravanas');
 IF d->>'tipo' IN('VENTA','COMPRA') AND d->>'modalidad_precio' IS NOT NULL THEN
  price=public.ganpro_money(d->>'precio_unitario');
  IF d->>'modalidad_precio'='KG' THEN
   IF d->>'kg' IS NULL OR (d->>'kg')::numeric<=0 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
   total=round((d->>'kg')::numeric*price,2);
  ELSIF d->>'modalidad_precio'='CABEZA' THEN total=price*n;
  ELSE RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
  IF d->>'tipo'='COMPRA' THEN details=jsonb_build_array(jsonb_build_object('categoria',d->>'categoria','cabezas',n));
  ELSE SELECT jsonb_agg(to_jsonb(x)) INTO details FROM(SELECT categoria,count(*) cabezas FROM public.animals WHERE upper(trim(id_caravana)) IN(SELECT upper(trim(value)) FROM jsonb_array_elements_text(d->'caravanas')) AND estado='ACTIVO' GROUP BY categoria) x; END IF;
  d=d||jsonb_build_object('monto',total::text,'detalle_categorias',details);
 END IF;
 RETURN public.ganpro_stock_movement_v50(d);
END $$;
REVOKE ALL ON FUNCTION public.ganpro_stock_movement_v50(jsonb),public.ganpro_stock_movement(jsonb) FROM PUBLIC;

-- 20261111000054_calendar_status.sql / SHA256 dc2476efc8e933e58663ba7bc2042d9140a630306af4d5c8094f0a8b21e1d7e1
CREATE FUNCTION public.ganpro_schedule_status(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
BEGIN
 IF d->>'estado' NOT IN('PENDIENTE','CANCELADO') THEN RAISE EXCEPTION 'GANPRO_SCHEDULE_APPLICATION'; END IF;
 UPDATE public.scheduled_operations SET estado=d->>'estado' WHERE id=d->>'id' AND estado<>'COMPLETADO';
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 RETURN jsonb_build_object('message',CASE WHEN d->>'estado'='CANCELADO' THEN 'Programación cancelada' ELSE 'Programación pendiente' END);
END $$;
REVOKE ALL ON FUNCTION public.ganpro_schedule_status(jsonb) FROM PUBLIC;

-- 20261111000055_whole_herd_schedule.sql / SHA256 ac77a29dac3880494df193742f48b8cbe1bf11149c313fb6dba61c92f35e1cff
CREATE OR REPLACE FUNCTION public.ganpro_capture_recipients() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE n int; unit_cost numeric; used jsonb; supply public.insumos_campo; BEGIN
 INSERT INTO public.aplicacion_animales(aplicacion_id,animal_id)
 SELECT NEW.id,a.id FROM public.ganpro_animals_at(NEW.fecha_aplicacion) a
 WHERE (NEW.animal_id IS NOT NULL AND a.id=NEW.animal_id) OR (NEW.animal_id IS NULL AND NEW.lote_id IS NOT NULL AND a.lote_id=NEW.lote_id) OR (NEW.animal_id IS NULL AND NEW.lote_id IS NULL);
 GET DIAGNOSTICS n=ROW_COUNT;
 IF n=0 THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 SELECT costo_unitario INTO unit_cost FROM public.operations_catalog WHERE id=NEW.operation_id;
 IF NEW.insumo_id IS NOT NULL OR EXISTS(SELECT 1 FROM public.insumos_campo WHERE operation_id=NEW.operation_id) THEN
  SELECT * INTO supply FROM public.insumos_campo WHERE id=NEW.insumo_id AND operation_id=NEW.operation_id AND tipo='MEDICAMENTO';
  IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_UNMANAGED_SUPPLY'; END IF;
  used=public.ganpro_supply_consume(jsonb_build_object('insumo_id',supply.id,'cantidad',coalesce(NEW.dosis,1)*n,'fecha',NEW.fecha_aplicacion,'lote_id',NEW.lote_id,'partida_id',NEW.partida_id,'motivo','Aplicación sanitaria','referencia_id',NEW.id));
  unit_cost=(used->>'costo')::numeric/nullif(coalesce(NEW.dosis,1)*n,0);
 END IF;
 UPDATE public.operation_logs SET receptores_fijados=true,cantidad_animales=n,costo_total=unit_cost*coalesce(NEW.dosis,1)*n WHERE id=NEW.id;
 RETURN NEW;
END $$;
CREATE OR REPLACE FUNCTION public.ganpro_health_apply(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE animal text; lot text; product public.operations_catalog; ts bigint:=(d->>'fecha')::bigint; BEGIN
 SELECT * INTO product FROM public.operations_catalog WHERE id=d->>'operation_id';
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 IF d->>'dosis' IS NOT NULL AND ((d->>'dosis')::numeric<=0 OR (d->>'dosis')::numeric='NaN'::numeric) THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF ts IS NULL OR ts<=0 OR (to_timestamp(ts/1000.0) AT TIME ZONE 'America/Argentina/Buenos_Aires')::date>(clock_timestamp() AT TIME ZONE 'America/Argentina/Buenos_Aires')::date THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF d->>'destino'='animal' THEN
  SELECT id INTO animal FROM public.animals WHERE upper(trim(id_caravana))=upper(trim(d->>'caravana')) AND estado='ACTIVO';
  IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 ELSIF d->>'destino'='lote' THEN
  SELECT id INTO lot FROM public.lotes WHERE id=d->>'lote_id';
  IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 ELSIF d->>'destino'='rodeo' THEN NULL;
 ELSE RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 INSERT INTO public.operation_logs(animal_id,lote_id,operation_id,fecha_aplicacion,fecha_fin_carencia,dosis,producto_lote,acta_numero,responsable,insumo_id,partida_id)
 VALUES(animal,lot,product.id,ts,CASE WHEN product.dias_carencia>0 THEN ts+(product.dias_carencia*86400000)::bigint END,(d->>'dosis')::float8,d->>'producto_lote',d->>'acta_numero',d->>'responsable',d->>'insumo_id',d->>'partida_id');
 IF d->>'scheduled_id' IS NOT NULL THEN
  UPDATE public.scheduled_operations SET estado='COMPLETADO' WHERE id=d->>'scheduled_id' AND operation_id=product.id AND lote_id IS NOT DISTINCT FROM lot AND estado='PENDIENTE';
  IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 END IF;
 RETURN jsonb_build_object('message','Aplicación y calendario guardados');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_capture_recipients(),public.ganpro_health_apply(jsonb) FROM PUBLIC;

-- 20261111000056_operation_dispatcher.sql / SHA256 42a53bdec6649d1092568b5845023493beedc1a43afdcacabceba81a77f8e50f
CREATE OR REPLACE FUNCTION public.ganpro_command(p_name text,p_key uuid,p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE cached public.command_receipts; result jsonb; fingerprint text; BEGIN
 PERFORM public.ganpro_lock();
 IF auth.uid() IS NULL OR coalesce(public.ganpro_rol(),'') NOT IN('admin','campo') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF (p_name LIKE 'bank.%' OR p_name IN('inventory.close','config.categories')) AND public.ganpro_rol()<>'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF p_key IS NULL OR p_data IS NULL OR octet_length(p_data::text)>4000000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 fingerprint=encode(sha256(convert_to(p_name||':'||p_data::text,'UTF8')),'hex');
 SELECT * INTO cached FROM public.command_receipts WHERE id=p_key;
 IF FOUND THEN
  IF cached.actor_id<>auth.uid() OR cached.command<>p_name OR cached.fingerprint<>fingerprint THEN RAISE EXCEPTION 'GANPRO_IDEMPOTENCY_CONFLICT'; END IF;
  RETURN cached.result;
 END IF;
 PERFORM set_config('ganpro.command',p_name,true);PERFORM set_config('ganpro.command_key',p_key::text,true);
 CASE p_name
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
 WHEN 'health.apply' THEN result=public.ganpro_health_apply(p_data);
 WHEN 'batch' THEN result=public.ganpro_apply_batch(p_data);
 ELSE RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END CASE;
 INSERT INTO public.command_receipts(id,actor_id,command,fingerprint,result) VALUES(p_key,auth.uid(),p_name,fingerprint,result);
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_command(text,uuid,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ganpro_command(text,uuid,jsonb) TO authenticated;

-- 20261111000057_trade_conditions.sql / SHA256 ded53d6267b96528d066ddb79bbd03cb24554a8de23f9e0938ab28b9c3688bae
ALTER TABLE public.movimientos_financieros
 ADD COLUMN desbaste_pct numeric(5,2) CHECK(desbaste_pct BETWEEN 0 AND 20),
 ADD COLUMN kg_facturados numeric(16,2) CHECK(kg_facturados>0),
 ADD COLUMN plazo_dias int CHECK(plazo_dias BETWEEN 0 AND 365),
 ADD COLUMN metodo_pago text CHECK(metodo_pago IN('A_CONVENIR','TRANSFERENCIA','EFECTIVO','CHEQUE','OTRO')),
 ADD COLUMN condiciones text CHECK(length(condiciones)<=1000);
CREATE OR REPLACE FUNCTION public.ganpro_stock_movement(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE tags jsonb; ids text[]; n int; price numeric; total numeric; details jsonb; shrink numeric:=coalesce((d->>'desbaste_pct')::numeric,0); billed numeric; days_ int:=(d->>'plazo_dias')::int; due_ bigint; BEGIN
 IF d ? 'animal_ids' THEN
  IF jsonb_typeof(d->'animal_ids')<>'array' THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
  SELECT array_agg(value) INTO ids FROM jsonb_array_elements_text(d->'animal_ids');
  IF coalesce(cardinality(ids),0)=0 OR cardinality(ids)>1000 OR EXISTS(SELECT 1 FROM unnest(ids) x GROUP BY x HAVING count(*)>1) THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
  SELECT jsonb_agg(id_caravana) INTO tags FROM public.animals WHERE id=ANY(ids) AND estado='ACTIVO';
  IF coalesce(jsonb_array_length(tags),0)<>cardinality(ids) THEN RAISE EXCEPTION 'GANPRO_INACTIVE_ANIMAL'; END IF;
  d=d||jsonb_build_object('caravanas',tags);
 ELSIF d->>'tipo' IN('COMPRA','NACIMIENTO') AND coalesce(jsonb_array_length(d->'caravanas'),0)=0 THEN
  n=(d->>'cantidad')::int;
  IF n IS NULL OR n NOT BETWEEN 1 AND 500 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
  SELECT jsonb_agg('SIN-CARAVANA-'||gen_random_uuid()::text) INTO tags FROM generate_series(1,n);
  d=d||jsonb_build_object('caravanas',tags);
 END IF;
 n=jsonb_array_length(d->'caravanas');
 IF nullif(d->>'categoria_filtro','') IS NOT NULL AND d->>'tipo' NOT IN('COMPRA','NACIMIENTO') AND EXISTS(SELECT 1 FROM public.animals WHERE upper(trim(id_caravana)) IN(SELECT upper(trim(value)) FROM jsonb_array_elements_text(d->'caravanas')) AND estado='ACTIVO' AND categoria<>d->>'categoria_filtro') THEN RAISE EXCEPTION 'GANPRO_CATEGORY_SELECTION'; END IF;
 IF shrink<0 OR shrink>20 OR shrink='NaN'::numeric OR (days_ IS NOT NULL AND days_ NOT BETWEEN 0 AND 365) OR length(d->>'condiciones')>1000 THEN RAISE EXCEPTION 'GANPRO_TRADE_TERMS'; END IF;
 IF days_ IS NOT NULL AND d->>'tipo' IN('VENTA','COMPRA') THEN
  due_=(extract(epoch FROM (((to_timestamp((d->>'fecha')::bigint/1000.0) AT TIME ZONE 'America/Argentina/Buenos_Aires')::date+days_+1)::timestamp AT TIME ZONE 'America/Argentina/Buenos_Aires'))*1000)::bigint-1;
  IF d->>'vencimiento' IS NOT NULL AND (to_timestamp((d->>'vencimiento')::bigint/1000.0) AT TIME ZONE 'America/Argentina/Buenos_Aires')::date<>(to_timestamp(due_/1000.0) AT TIME ZONE 'America/Argentina/Buenos_Aires')::date THEN RAISE EXCEPTION 'GANPRO_TRADE_TERMS'; END IF;
  d=d||jsonb_build_object('vencimiento',due_);
 END IF;
 IF d->>'tipo' IN('VENTA','COMPRA') AND d->>'modalidad_precio' IS NOT NULL THEN
  price=public.ganpro_money(d->>'precio_unitario');
  IF d->>'modalidad_precio'='KG' THEN
   IF d->>'kg' IS NULL OR (d->>'kg')::numeric<=0 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
   billed=round((d->>'kg')::numeric*(1-shrink/100),2);
   IF billed<=0 THEN RAISE EXCEPTION 'GANPRO_TRADE_TERMS'; END IF;
   total=round(billed*price,2);
  ELSIF d->>'modalidad_precio'='CABEZA' THEN
   IF shrink<>0 THEN RAISE EXCEPTION 'GANPRO_TRADE_TERMS'; END IF;
   total=price*n;
  ELSE RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
  IF d->>'tipo'='COMPRA' THEN details=jsonb_build_array(jsonb_build_object('categoria',d->>'categoria','cabezas',n));
  ELSE SELECT jsonb_agg(to_jsonb(x)) INTO details FROM(SELECT categoria,count(*) cabezas FROM public.animals WHERE upper(trim(id_caravana)) IN(SELECT upper(trim(value)) FROM jsonb_array_elements_text(d->'caravanas')) AND estado='ACTIVO' GROUP BY categoria) x; END IF;
  d=d||jsonb_build_object('monto',total::text,'detalle_categorias',details,'kg_facturados',billed,'desbaste_pct',shrink);
 END IF;
 RETURN public.ganpro_stock_movement_v50(d);
END $$;
REVOKE ALL ON FUNCTION public.ganpro_stock_movement_v50(jsonb),public.ganpro_stock_movement(jsonb) FROM PUBLIC;

-- 20261111000058_payment_conditions.sql / SHA256 aa264cc89b48c858d61e870cb8e8e6796ed711df9649c411553f34c2be8a6dc4
ALTER TABLE public.asientos_caja ADD COLUMN metodo_pago text CHECK(metodo_pago IN('TRANSFERENCIA','EFECTIVO','CHEQUE','OTRO'));
ALTER FUNCTION public.ganpro_finance_settle(jsonb) RENAME TO ganpro_finance_settle_v56;
CREATE FUNCTION public.ganpro_finance_settle(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE result jsonb; method_ text:=nullif(d->>'metodo_pago','A_CONVENIR'); BEGIN
 IF method_ IS NOT NULL AND method_ NOT IN('TRANSFERENCIA','EFECTIVO','CHEQUE','OTRO') THEN RAISE EXCEPTION 'GANPRO_TRADE_TERMS'; END IF;
 result=public.ganpro_finance_settle_v56(d);
 UPDATE public.asientos_caja SET metodo_pago=method_ WHERE id=result->>'id';
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_finance_settle_v56(jsonb),public.ganpro_finance_settle(jsonb) FROM PUBLIC;
CREATE OR REPLACE FUNCTION public.ganpro_finance_document(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE ident text; ts bigint:=(d->>'fecha')::bigint; amount numeric:=public.ganpro_money(d->>'monto'); BEGIN
 PERFORM public.ganpro_assert_open(ts);
 IF d->>'tipo' NOT IN('GASTO','INGRESO') OR nullif(trim(d->>'categoria'),'') IS NULL THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF coalesce((d->>'vencimiento')::bigint,ts)<ts THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
 IF d->>'categoria' IN('VENTA','COMPRA') AND current_setting('ganpro.command',true)<>'stock.movement' THEN RAISE EXCEPTION 'GANPRO_PLAN_REQUIRES_STOCK'; END IF;
 IF d->>'lote_id' IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.lotes WHERE id=d->>'lote_id') THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 INSERT INTO public.movimientos_financieros(tipo,categoria,lote_id,monto,fecha,descripcion,comprobante,dte_numero,cabezas,kg,categoria_animal,renspa_destino,dte_estado,cobrado,ledger_version,vencimiento,contraparte,centro_costo,animal_ids,modalidad_precio,precio_unitario,detalle_categorias,desbaste_pct,kg_facturados,plazo_dias,metodo_pago,condiciones)
 VALUES(d->>'tipo',d->>'categoria',d->>'lote_id',amount,ts,d->>'descripcion',d->>'comprobante',d->>'dte_numero',(d->>'cabezas')::int,(d->>'kg')::float8,d->>'categoria_animal',d->>'renspa_destino',CASE WHEN d->>'dte_numero' IS NOT NULL THEN 'EMITIDO' END,false,1,
 coalesce((d->>'vencimiento')::bigint,ts),d->>'contraparte',d->>'centro_costo',ARRAY(SELECT jsonb_array_elements_text(coalesce(d->'animal_ids','[]'))),d->>'modalidad_precio',(d->>'precio_unitario')::numeric,d->'detalle_categorias',(d->>'desbaste_pct')::numeric,(d->>'kg_facturados')::numeric,(d->>'plazo_dias')::int,d->>'metodo_pago',d->>'condiciones') RETURNING id INTO ident;
 IF d->>'pagado' IS NOT NULL THEN
  PERFORM public.ganpro_finance_settle(jsonb_build_object('movimiento_id',ident,'cuenta_id',d->>'cuenta_id','monto',d->>'pagado','fecha',ts,'metodo_pago',d->>'metodo_pago'));
 END IF;
 RETURN jsonb_build_object('id',ident,'message','Comprobante registrado');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_finance_document(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION public.ganpro_ledger_snapshot(p_month text) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE start_ms bigint; end_ms bigint; cutoff bigint; accounts jsonb; docs jsonb; entries jsonb; totals jsonb; legacy jsonb; BEGIN
 IF auth.uid() IS NULL OR public.ganpro_rol() IS NULL THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF p_month IS NULL OR p_month !~ '^\d{4}-(0[1-9]|1[0-2])$' THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 PERFORM public.ganpro_lock();
 start_ms=extract(epoch FROM ((p_month||'-01')::date::timestamp AT TIME ZONE 'America/Argentina/Buenos_Aires'))*1000;
 end_ms=extract(epoch FROM (((p_month||'-01')::date+interval '1 month')::timestamp AT TIME ZONE 'America/Argentina/Buenos_Aires'))*1000;
 cutoff=least(end_ms,extract(epoch FROM (((clock_timestamp() AT TIME ZONE 'America/Argentina/Buenos_Aires')::date)::timestamp AT TIME ZONE 'America/Argentina/Buenos_Aires'))*1000);
 SELECT coalesce(jsonb_agg(jsonb_build_object('id',id,'nombre',nombre,'saldo',saldo::text,'fecha_apertura',fecha_apertura) ORDER BY nombre),'[]') INTO accounts
 FROM(SELECT c.*,c.saldo_inicial+coalesce((SELECT sum(monto) FROM public.asientos_caja a WHERE a.cuenta_id=c.id AND fecha<end_ms),0) saldo FROM public.cuentas_caja c WHERE fecha_apertura<end_ms) q;
 SELECT coalesce(jsonb_agg(jsonb_build_object('id',id,'tipo',tipo,'categoria',categoria,'fecha',fecha,'vencimiento',vencimiento,'contraparte',contraparte,'descripcion',descripcion,'comprobante',comprobante,'monto',amount::text,'pagado',paid::text,'metodo_pago',q.metodo_pago,'plazo_dias',q.plazo_dias,'condiciones',q.condiciones,'pendiente',(amount-paid)::text) ORDER BY fecha DESC,id),'[]') INTO docs
 FROM(SELECT m.*,round(m.monto::numeric,2) amount,public.ganpro_paid(m.id,end_ms) paid FROM public.movimientos_financieros m WHERE ledger_version=1 AND coalesce(adopcion_fecha,fecha)<end_ms AND (anulado_en IS NULL OR anulado_en>=end_ms)) q;
 SELECT coalesce(jsonb_agg(jsonb_build_object('id',a.id,'cuenta_id',cuenta_id,'movimiento_id',movimiento_id,'transferencia_id',transferencia_id,'reversa_de',reversa_de,'monto',a.monto::text,'fecha',a.fecha,'motivo',a.motivo,'metodo_pago',a.metodo_pago) ORDER BY a.fecha DESC,a.created_at DESC),'[]') INTO entries FROM public.asientos_caja a WHERE a.fecha<end_ms;
 SELECT jsonb_build_object(
  'saldo',coalesce((SELECT sum((v->>'saldo')::numeric) FROM jsonb_array_elements(accounts) v),0)::text,
  'por_cobrar',coalesce(sum(amount-paid) FILTER(WHERE tipo='INGRESO'),0)::text,
  'por_pagar',coalesce(sum(amount-paid) FILTER(WHERE tipo='GASTO'),0)::text,
  'cobros_vencidos',coalesce(sum(amount-paid) FILTER(WHERE tipo='INGRESO' AND vencimiento<cutoff),0)::text,
  'pagos_vencidos',coalesce(sum(amount-paid) FILTER(WHERE tipo='GASTO' AND vencimiento<cutoff),0)::text
 ) INTO totals FROM(SELECT m.*,round(m.monto::numeric,2) amount,public.ganpro_paid(m.id,end_ms) paid FROM public.movimientos_financieros m WHERE ledger_version=1 AND coalesce(adopcion_fecha,fecha)<end_ms AND (anulado_en IS NULL OR anulado_en>=end_ms)) q;
 SELECT totals||jsonb_build_object('cobros',coalesce(sum(monto) FILTER(WHERE monto>0),0)::text,'pagos',(-coalesce(sum(monto) FILTER(WHERE monto<0),0))::text,'flujo',coalesce(sum(monto),0)::text) INTO totals FROM public.asientos_caja WHERE fecha>=start_ms AND fecha<end_ms AND transferencia_id IS NULL;
 SELECT jsonb_build_object('cantidad',count(*),'monto',coalesce(sum(monto::numeric),0)::text,'filas',(SELECT coalesce(jsonb_agg(x),'[]') FROM (SELECT id,tipo,descripcion,fecha,monto::text FROM public.movimientos_financieros WHERE ledger_version=0 ORDER BY fecha DESC LIMIT 100) x)) INTO legacy FROM public.movimientos_financieros WHERE ledger_version=0;
 RETURN jsonb_build_object('mes',p_month,'cuentas',accounts,'documentos',docs,'asientos',entries,'totales',totals,'anteriores',legacy);
END $$;
REVOKE ALL ON FUNCTION public.ganpro_ledger_snapshot(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ganpro_ledger_snapshot(text) TO authenticated;



-- 20261111000059_stock_groups_history.sql / SHA256 a5c22c71c8e0a48f8e2315a2f633b415b37ea0927bef0d9bb1587f3c19f35838
CREATE OR REPLACE FUNCTION public.ganpro_stock_save(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE previous public.animals; visual text:=nullif(trim(d->>'id_caravana'),''); result jsonb; BEGIN
 IF d->>'id' IS NOT NULL THEN SELECT * INTO previous FROM public.animals WHERE id=d->>'id'; END IF;
 IF visual IS NULL THEN
  IF previous.id IS NOT NULL AND NOT public.ganpro_pending_visual(previous) AND previous.id_caravana IS DISTINCT FROM d->>'rfid' THEN RAISE EXCEPTION 'GANPRO_VISUAL_REQUIRED'; END IF;
  visual=coalesce(previous.id_caravana,'SIN-CARAVANA-'||gen_random_uuid()::text);
 ELSIF visual ~* '^SIN-CARAVANA-' AND visual IS DISTINCT FROM previous.id_caravana THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 result=public.ganpro_stock_save_v47(d||jsonb_build_object('id_caravana',visual));
 IF previous.id IS NOT NULL AND (upper(trim(previous.id_caravana))<>upper(trim(visual)) OR previous.rfid IS DISTINCT FROM nullif(d->>'rfid','')) THEN
  INSERT INTO public.eventos(animal_id,tipo,timestamp,notas) VALUES(previous.id,'IDENTIFICACION',public.ganpro_now_ms(),'Identificación actualizada conservando la ficha y su historial');
 END IF;
 IF previous.id IS NOT NULL AND previous.categoria IS DISTINCT FROM d->>'categoria' THEN INSERT INTO public.eventos(animal_id,tipo,timestamp,notas) VALUES(previous.id,'RECATEGORIZACION',public.ganpro_now_ms(),previous.categoria||' → '||(d->>'categoria')); END IF;
 IF previous.id IS NULL THEN INSERT INTO public.eventos(animal_id,tipo,timestamp,notas) VALUES(result->>'id','ALTA_INICIAL',public.ganpro_now_ms(),'Alta de stock inicial; no es una compra ni un nacimiento'); END IF;
 RETURN result;
END $$;
CREATE FUNCTION public.ganpro_lot_save(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE ident text:=coalesce(d->>'id',gen_random_uuid()::text); old_ public.lotes; name_ text:=nullif(trim(d->>'nombre'),''); BEGIN
 IF name_ IS NULL OR length(name_)>200 OR length(d->>'descripcion')>1000 OR (d->>'hectareas')::numeric<0 OR (d->>'costo_alquiler_ha')::numeric<0 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF EXISTS(SELECT 1 FROM public.lotes WHERE lower(trim(nombre))=lower(name_) AND id<>ident) THEN RAISE EXCEPTION 'GANPRO_DUPLICATE_LOT'; END IF;
 SELECT * INTO old_ FROM public.lotes WHERE id=ident;
 IF FOUND THEN
  IF (d->>'expected_version')::bigint IS DISTINCT FROM old_.server_updated_at THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
  UPDATE public.lotes SET nombre=name_,descripcion=d->>'descripcion',ubicacion=d->>'ubicacion',hectareas=(d->>'hectareas')::float8,costo_alquiler_ha=(d->>'costo_alquiler_ha')::float8 WHERE id=ident;
 ELSE
  IF d ? 'id' THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
  INSERT INTO public.lotes(id,nombre,descripcion,ubicacion,hectareas,costo_alquiler_ha) VALUES(ident,name_,d->>'descripcion',d->>'ubicacion',(d->>'hectareas')::float8,(d->>'costo_alquiler_ha')::float8);
 END IF;
 RETURN jsonb_build_object('id',ident,'message','Lote ganadero guardado');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_lot_save(jsonb),public.ganpro_stock_save(jsonb) FROM PUBLIC;

-- 20261111000060_stock_contract.sql / SHA256 f8bbb0446acb4c844fbe1aba9ba1226b67defe9be515dfcc060c4452b0bb5451
CREATE OR REPLACE FUNCTION public.ganpro_command(p_name text,p_key uuid,p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE cached public.command_receipts; result jsonb; fingerprint text; BEGIN
 PERFORM public.ganpro_lock();
 IF auth.uid() IS NULL OR coalesce(public.ganpro_rol(),'') NOT IN('admin','campo') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF (p_name LIKE 'bank.%' OR p_name IN('inventory.close','config.categories')) AND public.ganpro_rol()<>'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF p_key IS NULL OR p_data IS NULL OR octet_length(p_data::text)>4000000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 fingerprint=encode(sha256(convert_to(p_name||':'||p_data::text,'UTF8')),'hex');
 SELECT * INTO cached FROM public.command_receipts WHERE id=p_key;
 IF FOUND THEN
  IF cached.actor_id<>auth.uid() OR cached.command<>p_name OR cached.fingerprint<>fingerprint THEN RAISE EXCEPTION 'GANPRO_IDEMPOTENCY_CONFLICT'; END IF;
  RETURN cached.result;
 END IF;
 PERFORM set_config('ganpro.command',p_name,true);PERFORM set_config('ganpro.command_key',p_key::text,true);
 CASE p_name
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
 WHEN 'health.apply' THEN result=public.ganpro_health_apply(p_data);
 WHEN 'batch' THEN result=public.ganpro_apply_batch(p_data);
 ELSE RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END CASE;
 INSERT INTO public.command_receipts(id,actor_id,command,fingerprint,result) VALUES(p_key,auth.uid(),p_name,fingerprint,result);
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_command(text,uuid,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ganpro_command(text,uuid,jsonb) TO authenticated;
CREATE FUNCTION public.ganpro_stock_capabilities() RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE dispatcher text; stock_ text; BEGIN
 IF auth.uid() IS NULL OR coalesce(public.ganpro_rol(),'') NOT IN('admin','campo','asesor') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 SELECT pg_get_functiondef('public.ganpro_command(text,uuid,jsonb)'::regprocedure) INTO dispatcher;
 SELECT pg_get_functiondef('public.ganpro_stock_movement(jsonb)'::regprocedure) INTO stock_;
 RETURN jsonb_build_object('version',60,'intake',position('WHEN ''stock.generic''' IN dispatcher)>0 AND to_regprocedure('public.ganpro_stock_generic(jsonb)') IS NOT NULL,'movement',position('jsonb_array_elements_text(d->''animal_ids'')' IN stock_)>0 AND position('desbaste_pct' IN stock_)>0 AND to_regprocedure('public.ganpro_finance_settle_v56(jsonb)') IS NOT NULL AND position('kg_facturados' IN pg_get_functiondef('public.ganpro_finance_document(jsonb)'::regprocedure))>0,'lots',position('WHEN ''stock.lot-save''' IN dispatcher)>0 AND to_regprocedure('public.ganpro_lot_save(jsonb)') IS NOT NULL);
END $$;
REVOKE ALL ON FUNCTION public.ganpro_stock_capabilities() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ganpro_stock_capabilities() TO authenticated;
NOTIFY pgrst, 'reload schema';

-- 20261124000061_treasury_snapshot.sql / SHA256 087b1dcc3f30c99ebece94797407215bfc23b4684ca0c62bc8dc848afdabc57b
CREATE FUNCTION public.ganpro_treasury_snapshot(p_as_of bigint DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE cash numeric; docs jsonb; BEGIN
 IF auth.uid() IS NULL OR public.ganpro_rol() IS NULL THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 p_as_of=coalesce(p_as_of,(extract(epoch FROM clock_timestamp())*1000)::bigint);
 IF p_as_of<0 OR p_as_of>(extract(epoch FROM clock_timestamp())*1000)::bigint THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 PERFORM public.ganpro_lock();
 SELECT coalesce(sum(c.saldo_inicial+coalesce((SELECT sum(a.monto) FROM public.asientos_caja a WHERE a.cuenta_id=c.id AND a.fecha<=p_as_of),0)),0)
 INTO cash FROM public.cuentas_caja c WHERE c.fecha_apertura<=p_as_of;
 SELECT coalesce(jsonb_agg(jsonb_build_object('id',id,'tipo',tipo,'categoria',categoria,'fecha',fecha,'vencimiento',vencimiento,
 'contraparte',contraparte,'descripcion',descripcion,'comprobante',comprobante,'monto',amount::text,'pagado',paid::text,'pendiente',(amount-paid)::text) ORDER BY vencimiento,id),'[]') INTO docs
 FROM(SELECT m.*,round(m.monto::numeric,2) amount,public.ganpro_paid(m.id,p_as_of+1) paid FROM public.movimientos_financieros m
 WHERE ledger_version=1 AND coalesce(adopcion_fecha,fecha)<=p_as_of AND (anulado_en IS NULL OR anulado_en>p_as_of)) q;
 RETURN jsonb_build_object('as_of',p_as_of,'saldo',cash::text,'documentos',docs);
END $$;
REVOKE ALL ON FUNCTION public.ganpro_treasury_snapshot(bigint) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ganpro_treasury_snapshot(bigint) TO authenticated;

-- 20261124000062_service_command.sql / SHA256 ea0928a850702763366062a9a1d2318ecf7cd0f455da3d8a158ebf867eb3a13a
CREATE FUNCTION public.ganpro_service_create(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE tags text[]; bulls text[]; mothers int; ident text; ts bigint:=(d->>'fecha_entrada')::bigint; finish bigint:=(d->>'fecha_salida')::bigint; BEGIN
 IF nullif(trim(d->>'temporada'),'') IS NULL OR ts IS NULL OR ts<=0 OR finish<ts THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.lotes WHERE id=d->>'lote_id') THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 SELECT array_agg(upper(trim(value))) INTO tags FROM jsonb_array_elements_text(d->'toros');
 IF coalesce(cardinality(tags),0)=0 OR EXISTS(SELECT 1 FROM unnest(tags) tag GROUP BY tag HAVING count(*)>1) THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 SELECT array_agg(id) INTO bulls FROM public.animals WHERE upper(trim(id_caravana))=ANY(tags) AND sexo='M' AND categoria='Toro' AND estado='ACTIVO';
 IF cardinality(bulls) IS DISTINCT FROM cardinality(tags) THEN RAISE EXCEPTION 'GANPRO_SEX_CATEGORY'; END IF;
 IF d->>'vientres' IS NOT NULL THEN
  mothers=(d->>'vientres')::int;IF mothers<=0 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 ELSE
  SELECT count(*) INTO mothers FROM public.ganpro_animals_at(ts) h JOIN public.animals a ON a.id=h.id WHERE h.lote_id=d->>'lote_id' AND a.sexo='H' AND a.categoria IN('Vaca','Vaquillona');
  IF mothers=0 THEN mothers=NULL; END IF;
 END IF;
 INSERT INTO public.servicios(temporada,lote_id,toros,vientres,fecha_entrada,fecha_salida,notas)
 VALUES(trim(d->>'temporada'),d->>'lote_id',bulls,mothers,ts,finish,d->>'notas') RETURNING id INTO ident;
 RETURN jsonb_build_object('id',ident,'message','Servicio registrado sin duplicar reenvíos');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_service_create(jsonb) FROM PUBLIC;
CREATE FUNCTION public.ganpro_paddock_save(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE ident text:=coalesce(d->>'id',gen_random_uuid()::text); old_ public.potreros; BEGIN
 IF nullif(trim(d->>'nombre'),'') IS NULL OR length(d->>'nombre')>200 OR (d->>'hectareas')::float8<0 OR (d->>'capacidad_ev')::float8<0
 OR (d->>'hectareas')::float8 IN('NaN'::float8,'Infinity'::float8) OR (d->>'capacidad_ev')::float8 IN('NaN'::float8,'Infinity'::float8) THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 SELECT * INTO old_ FROM public.potreros WHERE id=ident;
 IF FOUND THEN
  IF old_.server_updated_at IS DISTINCT FROM (d->>'expected_version')::bigint THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
  UPDATE public.potreros SET map_version=map_version+1,nombre=trim(d->>'nombre'),hectareas=(d->>'hectareas')::float8,recurso_forrajero=d->>'recurso_forrajero',capacidad_ev=(d->>'capacidad_ev')::float8 WHERE id=ident;
 ELSE
  IF d ? 'id' THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
  INSERT INTO public.potreros(id,nombre,hectareas,recurso_forrajero,capacidad_ev) VALUES(ident,trim(d->>'nombre'),(d->>'hectareas')::float8,d->>'recurso_forrajero',(d->>'capacidad_ev')::float8);
 END IF;
 RETURN jsonb_build_object('id',ident,'message','Potrero guardado');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_paddock_save(jsonb) FROM PUBLIC;
CREATE OR REPLACE FUNCTION public.ganpro_command(p_name text,p_key uuid,p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE cached public.command_receipts; result jsonb; fingerprint text; BEGIN
 PERFORM public.ganpro_lock();
 IF auth.uid() IS NULL OR coalesce(public.ganpro_rol(),'') NOT IN('admin','campo') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF (p_name LIKE 'bank.%' OR p_name IN('inventory.close','config.categories')) AND public.ganpro_rol()<>'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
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
 WHEN 'health.apply' THEN result=public.ganpro_health_apply(p_data);
 WHEN 'batch' THEN result=public.ganpro_apply_batch(p_data);
 ELSE RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END CASE;
 INSERT INTO public.command_receipts(id,actor_id,command,fingerprint,result) VALUES(p_key,auth.uid(),p_name,fingerprint,result);
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_command(text,uuid,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ganpro_command(text,uuid,jsonb) TO authenticated;
CREATE FUNCTION public.ganpro_analysis_capabilities() RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
BEGIN
 IF auth.uid() IS NULL OR public.ganpro_rol() IS NULL THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 RETURN jsonb_build_object('version',62,'service',position('WHEN ''repro.service''' IN pg_get_functiondef('public.ganpro_command(text,uuid,jsonb)'::regprocedure))>0,
 'paddock',to_regprocedure('public.ganpro_paddock_save(jsonb)') IS NOT NULL,'treasury',to_regprocedure('public.ganpro_treasury_snapshot(bigint)') IS NOT NULL);
END $$;
REVOKE ALL ON FUNCTION public.ganpro_analysis_capabilities() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ganpro_analysis_capabilities() TO authenticated;
DO $audit$ DECLARE t text; BEGIN
 FOREACH t IN ARRAY ARRAY['servicios','revisacion_toros','raciones','suplementos','operations_catalog','scheduled_operations','etapas_protocolo','precios_mercado'] LOOP
  IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid=('public.'||t)::regclass AND tgname='ganpro_audit') THEN
   EXECUTE format('CREATE TRIGGER ganpro_audit AFTER INSERT OR UPDATE OR DELETE ON public.%I FOR EACH ROW EXECUTE FUNCTION public.ganpro_audit_row()',t);
  END IF;
 END LOOP;
END $audit$;
NOTIFY pgrst, 'reload schema';

-- 20261124000063_measurement_provenance.sql / SHA256 8cf60c9b29d8a5b4fd25d47f72569aa44bb3f8579dca5af0068ad85d98409fe7
ALTER TABLE public.eventos ADD COLUMN origen_peso text NOT NULL DEFAULT 'LEGADO'
 CHECK(origen_peso IN('LEGADO','INDIVIDUAL','COLECTIVO','ESTIMADO'));
-- Invalid legacy readings retain their value, date and identity for review.
UPDATE public.eventos SET tipo='PESAJE_INCOMPLETO'
 WHERE tipo='PESAJE' AND (valor IS NULL OR valor<=0 OR valor>9999 OR valor='NaN'::float8);
-- The original amount and timestamp remain available. Purchase averages are estimates.
UPDATE public.eventos e SET tipo='PESO_ESTIMADO',origen_peso='COLECTIVO'
WHERE e.tipo='PESAJE' AND EXISTS(
 SELECT 1 FROM public.eventos entry WHERE entry.animal_id=e.animal_id
 AND entry.tipo='COMPRA' AND entry.timestamp=e.timestamp)
AND EXISTS(SELECT 1 FROM public.movimientos_financieros d WHERE e.animal_id=ANY(d.animal_ids)
 AND d.categoria='COMPRA' AND d.fecha=e.timestamp AND d.kg IS NOT NULL AND d.cabezas>0
 AND abs(e.valor-d.kg/d.cabezas)<0.0001);
-- A weight is a measurement only when the recorded operation provides that provenance.
UPDATE public.eventos e SET tipo='PESO_ESTIMADO',origen_peso='ESTIMADO'
 WHERE e.tipo='PESAJE' AND EXISTS(SELECT 1 FROM public.command_audit a
 WHERE a.table_name='eventos' AND a.record_id=e.id AND a.source='stock.generic');
UPDATE public.eventos e SET origen_peso='INDIVIDUAL'
 WHERE e.tipo='PESAJE' AND EXISTS(SELECT 1 FROM public.command_audit a
 WHERE a.table_name='eventos' AND a.record_id=e.id AND a.source IN('stock.save','stock.readings','stock.import','sync'));
UPDATE public.eventos SET tipo='PESO_ORIGEN_PENDIENTE' WHERE tipo='PESAJE' AND origen_peso='LEGADO';
CREATE FUNCTION public.ganpro_weight_origin() RETURNS trigger
LANGUAGE plpgsql SET search_path=public AS $$
BEGIN
 IF NEW.tipo='PESAJE' THEN
  IF NEW.valor IS NULL OR NEW.valor<=0 OR NEW.valor>9999 OR NEW.valor='NaN'::float8 THEN
   RAISE EXCEPTION 'GANPRO_INVALID_INPUT';
  END IF;
  IF current_setting('ganpro.command',true) IN('stock.movement','stock.generic') THEN
   NEW.tipo='PESO_ESTIMADO';NEW.origen_peso=CASE WHEN current_setting('ganpro.command',true)='stock.generic' THEN 'ESTIMADO' ELSE 'COLECTIVO' END;
  ELSE NEW.origen_peso='INDIVIDUAL'; END IF;
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER weight_origin BEFORE INSERT ON public.eventos
 FOR EACH ROW EXECUTE FUNCTION public.ganpro_weight_origin();

ALTER TABLE public.potrero_feeding_logs ADD COLUMN kg_materia_seca numeric(18,4);
CREATE FUNCTION public.ganpro_feeding_dry_matter() RETURNS trigger
LANGUAGE plpgsql SET search_path=public AS $$
DECLARE fraction numeric; BEGIN
 IF current_setting('ganpro.command',true)='nutrition.deliver' THEN
  SELECT sum((x->>'porcentaje')::numeric*s.materia_seca_pct/10000)
  INTO fraction FROM jsonb_array_elements(NEW.snapshot_formula) x
  JOIN public.suplementos s ON s.id=x->>'suplemento_id';
  IF fraction IS NULL OR fraction<=0 OR fraction>1 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
  NEW.kg_materia_seca=round(NEW.cantidad_kg::numeric*fraction,4);
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER feeding_dry_matter BEFORE INSERT ON public.potrero_feeding_logs
 FOR EACH ROW EXECUTE FUNCTION public.ganpro_feeding_dry_matter();
REVOKE ALL ON FUNCTION public.ganpro_weight_origin(),public.ganpro_feeding_dry_matter() FROM PUBLIC;

-- 20261124000064_reversal_production.sql / SHA256 8a69eeb21761114e3873712c97e73a0bcdecbe728be15de1a8651866ec89e176
CREATE OR REPLACE FUNCTION public.ganpro_inventory_close(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=public AS $$
DECLARE a public.animals; price numeric; animals jsonb:='[]'; supplies jsonb; heads int:=0; kg numeric:=0; val numeric:=0; supplies_value numeric;
 ident text; ts bigint:=public.ganpro_next_sync_ms(); wall_ms bigint:=(extract(epoch FROM clock_timestamp())*1000)::bigint; previous public.inventario_cierres; result jsonb; income numeric; expense numeric; consumption numeric; sold_kg numeric; bought_kg numeric; reversal_income numeric; reversal_expense numeric; missing_kg boolean; reversed_sale_kg numeric; reversed_purchase_kg numeric; reversal_missing boolean; BEGIN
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
  INTO income,expense,sold_kg,bought_kg FROM public.movimientos_financieros m WHERE m.server_created_at>previous.receipt_tick AND m.server_created_at<=ts AND anulado_en IS NULL;
  SELECT coalesce(sum(-(next->>'monto')::numeric) FILTER(WHERE next->>'tipo'='INGRESO'),0),coalesce(sum(-(next->>'monto')::numeric) FILTER(WHERE next->>'tipo'='GASTO' AND NOT (next->>'es_inventario')::boolean),0)
  INTO reversal_income,reversal_expense FROM public.command_audit JOIN public.movimientos_financieros original_doc ON original_doc.id=command_audit.record_id WHERE table_name='movimientos_financieros' AND command_audit.previous->>'anulado_en' IS NULL AND next->>'anulado_en' IS NOT NULL AND command_audit.recorded_tick>previous.receipt_tick AND command_audit.recorded_tick<=ts AND original_doc.server_created_at<=previous.receipt_tick;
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
  SELECT EXISTS(SELECT 1 FROM public.movimientos_financieros m WHERE m.server_created_at>previous.receipt_tick AND m.server_created_at<=ts AND m.categoria IN('COMPRA','VENTA') AND m.kg IS NULL AND m.anulado_en IS NULL) INTO missing_kg;
  SELECT -coalesce(sum(valor),0) INTO consumption FROM public.insumo_movimientos WHERE origen='CONSUMO' AND registrado_en>previous.receipt_tick AND registrado_en<=ts;
  result=jsonb_build_object('desde',previous.fecha,'ingresos',income,'gastos',expense,'consumos',consumption,'variacion_animales',val-previous.valor_animales,
   'produccion_kg',CASE WHEN missing_kg OR reversal_missing THEN NULL ELSE sold_kg-bought_kg+kg-previous.kg END,'margen',income-expense-consumption+val-previous.valor_animales);
 END IF;
 INSERT INTO public.inventario_cierres(fecha,receipt_tick,cabezas,kg,valor_animales,valor_insumos,animales,insumos,resultado,actor_id)
 VALUES(wall_ms,ts,heads,kg,val,supplies_value,animals,supplies,result,auth.uid()) RETURNING id INTO ident;
 RETURN jsonb_build_object('id',ident,'message','Inventario físico y valuación conservados; comparación disponible desde el segundo corte');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_inventory_close(jsonb) FROM PUBLIC;

-- 20261124000065_profile_admission.sql / SHA256 92982676e29b1d62112f4c802d595b61b3ed127672c11b1c64829c98798dfcb8
ALTER TABLE public.perfiles ADD COLUMN aprobado boolean NOT NULL DEFAULT true;
ALTER TABLE public.perfiles ALTER COLUMN aprobado SET DEFAULT false;
CREATE OR REPLACE FUNCTION public.ganpro_rol() RETURNS text
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=public AS $$
 SELECT rol FROM public.perfiles WHERE id=auth.uid() AND aprobado
$$;
CREATE OR REPLACE FUNCTION public.ganpro_crear_perfil() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
BEGIN
 PERFORM public.ganpro_lock();
 INSERT INTO public.perfiles(id,email,nombre,rol,aprobado)
 VALUES(NEW.id,NEW.email,coalesce(NEW.raw_user_meta_data->>'nombre',split_part(NEW.email,'@',1)),'asesor',false);
 RETURN NEW;
END $$;
CREATE OR REPLACE FUNCTION public.ganpro_last_admin() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
BEGIN
 IF OLD.rol='admin' AND OLD.aprobado AND
 (TG_OP='DELETE' OR NEW.rol<>'admin' OR NOT NEW.aprobado) AND
 (SELECT count(*) FROM public.perfiles WHERE rol='admin' AND aprobado)<=1
 THEN RAISE EXCEPTION 'GANPRO_LAST_ADMIN'; END IF;
 RETURN coalesce(NEW,OLD);
END $$;
REVOKE ALL ON FUNCTION public.ganpro_crear_perfil(),public.ganpro_last_admin() FROM PUBLIC;

-- 20261124000066_device_sync.sql / SHA256 3a648170ac021b08247641a27ebe741cedd1f0edf50e0200d0b46deb1b3d3aba
CREATE TABLE public.dispositivos_campo(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),usuario_id uuid NOT NULL REFERENCES public.perfiles(id),
 nombre text NOT NULL CHECK(length(nombre) BETWEEN 1 AND 120),token_hash text NOT NULL UNIQUE,
 revocado_en bigint,created_at bigint NOT NULL DEFAULT public.ganpro_now_ms()
);
ALTER TABLE public.dispositivos_campo ENABLE ROW LEVEL SECURITY;
CREATE POLICY device_admin ON public.dispositivos_campo FOR SELECT TO authenticated
 USING(public.ganpro_rol()='admin');
CREATE FUNCTION public.ganpro_device_register(p_user uuid,p_name text,p_key uuid DEFAULT gen_random_uuid()) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE token text:=encode(gen_random_bytes(32),'hex'); device uuid; receipt public.command_receipts; result jsonb;
 fingerprint text:=encode(sha256(convert_to(jsonb_build_object('user',p_user,'name',p_name)::text,'UTF8')),'hex'); BEGIN
 IF public.ganpro_rol()<>'admin' OR public.ganpro_rol() IS NULL THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_lock();
 SELECT * INTO receipt FROM public.command_receipts WHERE id=p_key;
 IF FOUND THEN
  IF receipt.actor_id<>auth.uid() OR receipt.command<>'config.device-register' OR receipt.fingerprint<>fingerprint THEN RAISE EXCEPTION 'GANPRO_IDEMPOTENCY_CONFLICT'; END IF;
  RETURN receipt.result;
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.perfiles WHERE id=p_user AND aprobado AND rol IN('admin','campo')) THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 INSERT INTO public.dispositivos_campo(usuario_id,nombre,token_hash)
 VALUES(p_user,trim(p_name),encode(sha256(convert_to(token,'UTF8')),'hex')) RETURNING id INTO device;
 result=jsonb_build_object('id',device,'token',token);
 INSERT INTO public.command_receipts(id,actor_id,command,fingerprint,result) VALUES(p_key,auth.uid(),'config.device-register',fingerprint,result);
 RETURN result;
END $$;
CREATE FUNCTION public.ganpro_device_revoke(p_id uuid) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
BEGIN
 IF public.ganpro_rol()<>'admin' OR public.ganpro_rol() IS NULL THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 UPDATE public.dispositivos_campo SET revocado_en=public.ganpro_now_ms() WHERE id=p_id;
END $$;
CREATE FUNCTION public.ganpro_device_exchange(p_hash text,p_action text,p_since bigint DEFAULT 0,p_changes jsonb DEFAULT '{}') RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE device public.dispositivos_campo; result jsonb; operator_role text; BEGIN
 PERFORM public.ganpro_lock();
 SELECT d.* INTO device FROM public.dispositivos_campo d JOIN public.perfiles p ON p.id=d.usuario_id
 WHERE d.token_hash=p_hash AND d.revocado_en IS NULL AND p.aprobado AND p.rol IN('admin','campo');
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_UNAUTHORIZED'; END IF;
 PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',device.usuario_id,'role','authenticated')::text,true);
 PERFORM set_config('ganpro.device',device.id::text,true);
 operator_role=public.ganpro_rol();
 IF p_action='ping' THEN RETURN jsonb_build_object('ok',true,'timestamp',public.ganpro_now_ms()); END IF;
 IF p_action='command' THEN
  IF p_changes->>'device_id' IS DISTINCT FROM device.id::text THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
  IF p_changes->>'name' NOT IN('finance.document','health.apply','health.apply-many','stock.movement','stock.generic','stock.readings','stock.save','repro.stage')
  THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
  RETURN public.ganpro_command(p_changes->>'name',(p_changes->>'key')::uuid,p_changes->'data');
 END IF;
 IF p_action='push' THEN
  PERFORM public.ganpro_sync_push(p_changes,p_since);
  RETURN jsonb_build_object('ok',true);
 END IF;
 IF p_action='pull' THEN
  result=public.ganpro_sync_pull(p_since);
  RETURN result||jsonb_build_object('ganpro',jsonb_build_object(
   'role',operator_role,'deviceId',device.id,'asOf',public.ganpro_now_ms(),
   'withdrawals',(SELECT coalesce(jsonb_agg(jsonb_build_object('animalId',a.id,'until',l.until)),'[]')
    FROM public.animals a JOIN LATERAL(
     SELECT max(fecha_fin_carencia) until FROM public.operation_logs log
     WHERE log.fecha_fin_carencia>public.ganpro_now_ms() AND log.fecha_aplicacion<=public.ganpro_now_ms()
     AND (log.animal_id=a.id OR EXISTS(SELECT 1 FROM public.aplicacion_animales r WHERE r.aplicacion_id=log.id AND r.animal_id=a.id))
    ) l ON l.until IS NOT NULL),
   'healthSupplies',(SELECT coalesce(jsonb_agg(jsonb_build_object('id',id,'operationId',operation_id,'unit',unidad)),'[]') FROM public.insumos_campo WHERE tipo='MEDICAMENTO'),
   'batches',(SELECT coalesce(jsonb_agg(jsonb_build_object('id',id,'supplyId',insumo_id,'name',nombre,'quantity',cantidad::float8,'expiresAt',caducidad)),'[]') FROM public.insumo_partidas WHERE cantidad>0),
   'treasury',CASE WHEN operator_role='admin' THEN public.ganpro_treasury_snapshot() ELSE NULL END));
 END IF;
 RAISE EXCEPTION 'GANPRO_INVALID_INPUT';
END $$;
REVOKE ALL ON FUNCTION public.ganpro_device_register(uuid,text,uuid),public.ganpro_device_revoke(uuid),public.ganpro_device_exchange(text,text,bigint,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ganpro_device_register(uuid,text,uuid),public.ganpro_device_revoke(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.ganpro_device_exchange(text,text,bigint,jsonb) TO service_role;
CREATE OR REPLACE FUNCTION public.ganpro_command(p_name text,p_key uuid,p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE cached public.command_receipts; result jsonb; fingerprint text; BEGIN
 IF public.ganpro_rol()<>'admin' AND p_data->>'pagado' IS NOT NULL
 AND coalesce((p_data->>'pagado')::numeric,0)<>0 THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_lock();
 IF auth.uid() IS NULL OR coalesce(public.ganpro_rol(),'') NOT IN('admin','campo') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF (p_name LIKE 'bank.%' OR p_name IN('inventory.close','config.categories','finance.account','finance.settle','finance.transfer','finance.reverse','finance.void','finance.close','finance.adopt')) AND public.ganpro_rol()<>'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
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
 WHEN 'health.apply' THEN result=public.ganpro_health_apply(p_data);
 WHEN 'batch' THEN result=public.ganpro_apply_batch(p_data);
 ELSE RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END CASE;
 INSERT INTO public.command_receipts(id,actor_id,command,fingerprint,result) VALUES(p_key,auth.uid(),p_name,fingerprint,result);
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_command(text,uuid,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ganpro_command(text,uuid,jsonb) TO authenticated;


-- 20261124000067_company_funding.sql / SHA256 5c683c2e01ee032d2d236a6c84ed30aeac2b52653c0a900a42f646e8410f860a
ALTER TABLE public.asientos_caja ADD COLUMN naturaleza text NOT NULL DEFAULT 'OPERATIVO'
 CHECK(naturaleza IN('OPERATIVO','APORTE','RETIRO','PRESTAMO','CAPITAL'));
CREATE TABLE public.financiamientos(
 id text PRIMARY KEY DEFAULT gen_random_uuid()::text,acreedor text NOT NULL,
 principal numeric(16,2) NOT NULL CHECK(principal>0),saldo numeric(16,2) NOT NULL CHECK(saldo>=0),
 fecha bigint NOT NULL,vencimiento bigint NOT NULL CHECK(vencimiento>=fecha)
);
CREATE TABLE public.movimientos_capital(
 id text PRIMARY KEY DEFAULT gen_random_uuid()::text,financiamiento_id text REFERENCES public.financiamientos(id),
 asiento_id text NOT NULL UNIQUE REFERENCES public.asientos_caja(id),tipo text NOT NULL,
 capital numeric(16,2) NOT NULL,interes numeric(16,2) NOT NULL DEFAULT 0
);
CREATE FUNCTION public.ganpro_company_funding(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=public AS $$
DECLARE kind text:=d->>'tipo'; amount numeric:=public.ganpro_money(d->>'monto');
 interest numeric:=coalesce((d->>'interes')::numeric,0); ts bigint:=(d->>'fecha')::bigint;
 loan public.financiamientos; entry_id text; loan_id text; result jsonb;
BEGIN
 IF public.ganpro_rol()<>'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_assert_open(ts);
 IF NOT EXISTS(SELECT 1 FROM public.cuentas_caja WHERE id=d->>'cuenta_id' AND fecha_apertura<=ts)
 OR nullif(trim(d->>'motivo'),'') IS NULL OR (kind<>'CAPITAL' AND interest<>0) OR interest<0 OR interest='NaN'::numeric
 THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 IF kind='PRESTAMO' THEN
  IF nullif(trim(d->>'acreedor'),'') IS NULL OR (d->>'vencimiento')::bigint<ts THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
  INSERT INTO public.financiamientos(acreedor,principal,saldo,fecha,vencimiento)
  VALUES(d->>'acreedor',amount,amount,ts,(d->>'vencimiento')::bigint) RETURNING id INTO loan_id;
 ELSIF kind='CAPITAL' THEN
  SELECT * INTO loan FROM public.financiamientos WHERE id=d->>'financiamiento_id';
  IF NOT FOUND OR amount>loan.saldo OR ts<loan.fecha THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
  loan_id=loan.id;
  UPDATE public.financiamientos SET saldo=saldo-amount WHERE id=loan.id;
 ELSIF kind NOT IN('APORTE','RETIRO') OR interest<>0 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT';
 END IF;
 INSERT INTO public.asientos_caja(cuenta_id,monto,fecha,motivo,actor_id,naturaleza)
 VALUES(d->>'cuenta_id',CASE WHEN kind IN('CAPITAL','RETIRO') THEN -amount ELSE amount END,
 ts,d->>'motivo',auth.uid(),kind) RETURNING id INTO entry_id;
 INSERT INTO public.movimientos_capital(financiamiento_id,asiento_id,tipo,capital,interes)
 VALUES(loan_id,entry_id,kind,amount,interest);
 IF interest>0 THEN
  PERFORM set_config('ganpro.command','finance.document',true);
  result=public.ganpro_finance_document(jsonb_build_object('tipo','GASTO','categoria','INTERESES',
   'monto',interest::text,'fecha',ts,'vencimiento',ts,'contraparte',loan.acreedor,
   'descripcion','Intereses de financiamiento '||loan_id,'pagado',interest::text,'cuenta_id',d->>'cuenta_id'));
  PERFORM set_config('ganpro.command','company.funding',true);
 END IF;
 RETURN jsonb_build_object('id',entry_id,'message','Movimiento de capital y caja registrados','financiamiento_id',loan_id);
END $$;
REVOKE ALL ON FUNCTION public.ganpro_company_funding(jsonb) FROM PUBLIC;
DO $$ DECLARE t text; BEGIN
 FOREACH t IN ARRAY ARRAY['financiamientos','movimientos_capital'] LOOP
  EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY',t);
  EXECUTE format('CREATE POLICY company_read ON public.%I FOR SELECT TO authenticated USING(public.ganpro_rol() IS NOT NULL)',t);
  EXECUTE format('CREATE TRIGGER ganpro_audit AFTER INSERT OR UPDATE OR DELETE ON public.%I FOR EACH ROW EXECUTE FUNCTION public.ganpro_audit_row()',t);
 END LOOP;
END $$;

-- 20261124000068_counterparties.sql / SHA256 415f56862301d10a004b87ff23a5b00ee6886e4e244e784ac5c57f07f572fb90
CREATE TABLE public.terceros(
 id text PRIMARY KEY DEFAULT gen_random_uuid()::text,nombre text NOT NULL CHECK(length(trim(nombre)) BETWEEN 1 AND 200),
 documento text,contacto text,notas text,server_updated_at bigint NOT NULL DEFAULT public.ganpro_next_sync_ms()
);
CREATE UNIQUE INDEX terceros_name ON public.terceros(lower(trim(nombre)));
ALTER TABLE public.terceros ENABLE ROW LEVEL SECURITY;
CREATE POLICY thirdparty_read ON public.terceros FOR SELECT TO authenticated USING(public.ganpro_rol() IS NOT NULL);
ALTER TABLE public.movimientos_financieros ADD COLUMN tercero_id text REFERENCES public.terceros(id);
CREATE FUNCTION public.ganpro_counterparty_save(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=public AS $$
DECLARE ident text:=coalesce(d->>'id',gen_random_uuid()::text); old public.terceros; BEGIN
 IF length(d->>'nombre')>200 OR length(d->>'contacto')>300 OR length(d->>'notas')>2000
 OR nullif(trim(d->>'nombre'),'') IS NULL THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF EXISTS(SELECT 1 FROM public.terceros WHERE lower(trim(nombre))=lower(trim(d->>'nombre')) AND id<>ident) THEN RAISE EXCEPTION 'GANPRO_DUPLICATE_PARTY'; END IF;
 SELECT * INTO old FROM public.terceros WHERE id=ident;
 IF NOT FOUND AND d ? 'id' THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 IF FOUND AND old.server_updated_at IS DISTINCT FROM (d->>'expected_version')::bigint THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 INSERT INTO public.terceros(id,nombre,documento,contacto,notas) VALUES(ident,trim(d->>'nombre'),d->>'documento',d->>'contacto',d->>'notas')
 ON CONFLICT(id) DO UPDATE SET nombre=EXCLUDED.nombre,documento=EXCLUDED.documento,contacto=EXCLUDED.contacto,notas=EXCLUDED.notas,server_updated_at=public.ganpro_next_sync_ms();
 RETURN jsonb_build_object('id',ident,'message','Cliente / proveedor guardado');
END $$;
ALTER FUNCTION public.ganpro_finance_document(jsonb) RENAME TO ganpro_finance_document_v66;
CREATE FUNCTION public.ganpro_finance_document(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=public AS $$
DECLARE party public.terceros; result jsonb; BEGIN
 IF nullif(d->>'tercero_id','') IS NOT NULL THEN
  SELECT * INTO party FROM public.terceros WHERE id=d->>'tercero_id';
  IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
  d=d||jsonb_build_object('contraparte',party.nombre);
 END IF;
 result=public.ganpro_finance_document_v66(d);
 IF party.id IS NOT NULL THEN UPDATE public.movimientos_financieros SET tercero_id=party.id WHERE id=result->>'id'; END IF;
 RETURN result;
END $$;
CREATE TRIGGER ganpro_audit AFTER INSERT OR UPDATE OR DELETE ON public.terceros FOR EACH ROW EXECUTE FUNCTION public.ganpro_audit_row();
REVOKE ALL ON FUNCTION public.ganpro_counterparty_save(jsonb),public.ganpro_finance_document_v66(jsonb),public.ganpro_finance_document(jsonb) FROM PUBLIC;

-- 20261124000069_business_dispatcher.sql / SHA256 586c16c33e3e4a703026d0ff17eadd2dd75076cde350c9950e7b495c06370822
CREATE OR REPLACE FUNCTION public.ganpro_command(p_name text,p_key uuid,p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE cached public.command_receipts; result jsonb; fingerprint text; BEGIN
 IF public.ganpro_rol()<>'admin' AND p_data->>'pagado' IS NOT NULL
 AND coalesce((p_data->>'pagado')::numeric,0)<>0 THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_lock();
 IF auth.uid() IS NULL OR coalesce(public.ganpro_rol(),'') NOT IN('admin','campo') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF (p_name LIKE 'bank.%' OR p_name IN('inventory.close','config.categories','company.funding','finance.account','finance.settle','finance.transfer','finance.reverse','finance.void','finance.close','finance.adopt')) AND public.ganpro_rol()<>'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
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
 WHEN 'health.apply' THEN result=public.ganpro_health_apply(p_data);
 WHEN 'company.funding' THEN result=public.ganpro_company_funding(p_data);
 WHEN 'counterparty.save' THEN result=public.ganpro_counterparty_save(p_data);
 WHEN 'batch' THEN result=public.ganpro_apply_batch(p_data);
 ELSE RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END CASE;
 INSERT INTO public.command_receipts(id,actor_id,command,fingerprint,result) VALUES(p_key,auth.uid(),p_name,fingerprint,result);
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_command(text,uuid,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ganpro_command(text,uuid,jsonb) TO authenticated;

NOTIFY pgrst, 'reload schema';

-- 20261124000070_saved_analysis.sql / SHA256 617f968891f3b645cf027c4c4668ba2e956e7f1e2d108edaba32c874ce758b6e
CREATE TABLE public.investigaciones(
 id text PRIMARY KEY DEFAULT gen_random_uuid()::text,parent_id text REFERENCES public.investigaciones(id),
 titulo text NOT NULL,pregunta text NOT NULL,metodo text NOT NULL,conclusion text,
 filtros jsonb NOT NULL,supuestos jsonb NOT NULL,fuentes jsonb NOT NULL,snapshot jsonb NOT NULL,
 actor_id uuid NOT NULL REFERENCES public.perfiles(id),fecha bigint NOT NULL DEFAULT public.ganpro_now_ms()
);
ALTER TABLE public.investigaciones ENABLE ROW LEVEL SECURITY;
CREATE POLICY analysis_read ON public.investigaciones FOR SELECT TO authenticated USING(public.ganpro_rol() IS NOT NULL);
CREATE FUNCTION public.ganpro_analysis_save(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=public AS $$
DECLARE from_ts bigint:=(d->>'desde')::bigint; to_ts bigint:=(d->>'hasta')::bigint; ident text;
 snap jsonb; sources jsonb:=coalesce(d->'fuentes','[]'); BEGIN
 IF nullif(trim(d->>'titulo'),'') IS NULL OR length(d->>'titulo')>200
 OR nullif(trim(d->>'pregunta'),'') IS NULL OR length(d->>'pregunta')>3000
 OR nullif(trim(d->>'metodo'),'') IS NULL OR length(d->>'metodo')>3000 OR length(d->>'conclusion')>5000
 OR from_ts IS NULL OR to_ts IS NULL OR from_ts>to_ts
 OR jsonb_typeof(sources)<>'array' OR jsonb_array_length(sources)>30
 OR jsonb_typeof(coalesce(d->'supuestos','{}'))<>'object' OR octet_length(d::text)>60000
 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(sources) src WHERE src->>'url' IS NULL OR src->>'url'!~'^https?://' OR nullif(trim(src->>'titulo'),'') IS NULL OR length(src->>'titulo')>300)
 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF d->>'lote_id' IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.lotes WHERE id=d->>'lote_id') THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 SELECT jsonb_build_object('version',1,'corte',public.ganpro_now_ms(),
 'animals',(SELECT coalesce(jsonb_agg(jsonb_build_object('id',id,'categoria',categoria,'estado',estado,'peso_actual',peso_actual,'lote_id',lote_id)),'[]')
 FROM public.animals WHERE estado='ACTIVO' AND (d->>'lote_id' IS NULL OR lote_id=d->>'lote_id')),
 'documentos',(SELECT coalesce(jsonb_agg(jsonb_build_object('id',id,'tipo',tipo,'categoria',categoria,'monto',monto,'fecha',fecha)),'[]')
 FROM public.movimientos_financieros WHERE fecha BETWEEN from_ts AND to_ts AND anulado_en IS NULL AND NOT es_inventario AND (d->>'lote_id' IS NULL OR lote_id=d->>'lote_id')),
 'precios',(SELECT coalesce(jsonb_agg(to_jsonb(p)),'[]') FROM (SELECT * FROM public.precios_mercado WHERE fecha<=public.ganpro_now_ms() ORDER BY fecha DESC LIMIT 1) p))
 INTO snap;
 INSERT INTO public.investigaciones(parent_id,titulo,pregunta,metodo,conclusion,filtros,supuestos,fuentes,snapshot,actor_id)
 VALUES(d->>'parent_id',d->>'titulo',d->>'pregunta',d->>'metodo',d->>'conclusion',
 jsonb_build_object('desde',from_ts,'hasta',to_ts,'lote_id',d->>'lote_id'),coalesce(d->'supuestos','{}'),sources,snap,auth.uid())
 RETURNING id INTO ident;
 RETURN jsonb_build_object('id',ident,'message','Análisis y datos de origen conservados');
END $$;
CREATE TRIGGER ganpro_audit AFTER INSERT ON public.investigaciones FOR EACH ROW EXECUTE FUNCTION public.ganpro_audit_row();
REVOKE ALL ON FUNCTION public.ganpro_analysis_save(jsonb) FROM PUBLIC;

-- 20261124000071_analysis_dispatcher.sql / SHA256 0f0d6afda6bc902a10fa3f4d9678f66391fd7dcc700e80ed05b6ee3a06684e62
CREATE OR REPLACE FUNCTION public.ganpro_command(p_name text,p_key uuid,p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE cached public.command_receipts; result jsonb; fingerprint text; BEGIN
 IF public.ganpro_rol()<>'admin' AND p_data->>'pagado' IS NOT NULL
 AND coalesce((p_data->>'pagado')::numeric,0)<>0 THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_lock();
 IF auth.uid() IS NULL OR coalesce(public.ganpro_rol(),'') NOT IN('admin','campo') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF (p_name LIKE 'bank.%' OR p_name IN('inventory.close','config.categories','company.funding','finance.account','finance.settle','finance.transfer','finance.reverse','finance.void','finance.close','finance.adopt')) AND public.ganpro_rol()<>'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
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
 WHEN 'health.apply' THEN result=public.ganpro_health_apply(p_data);
 WHEN 'company.funding' THEN result=public.ganpro_company_funding(p_data);
 WHEN 'counterparty.save' THEN result=public.ganpro_counterparty_save(p_data);
 WHEN 'analysis.save' THEN result=public.ganpro_analysis_save(p_data);
 WHEN 'batch' THEN result=public.ganpro_apply_batch(p_data);
 ELSE RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END CASE;
 INSERT INTO public.command_receipts(id,actor_id,command,fingerprint,result) VALUES(p_key,auth.uid(),p_name,fingerprint,result);
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_command(text,uuid,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ganpro_command(text,uuid,jsonb) TO authenticated;

NOTIFY pgrst, 'reload schema';

-- 20261124000072_funding_corrections.sql / SHA256 c6075a6535575c33fc562a0027765b6ce9f66f7fdb0915e9948d400558c2861c
ALTER TABLE public.financiamientos ADD COLUMN anulado_en bigint;
ALTER TABLE public.movimientos_capital ADD COLUMN anulado_en bigint,
 ADD COLUMN interes_documento_id text REFERENCES public.movimientos_financieros(id);
CREATE FUNCTION public.ganpro_guard_capital_reversal() RETURNS trigger
LANGUAGE plpgsql SET search_path=public AS $$
DECLARE nature text; BEGIN
 IF NEW.reversa_de IS NOT NULL THEN
  SELECT naturaleza INTO nature FROM public.asientos_caja WHERE id=NEW.reversa_de;
  IF nature<>'OPERATIVO' AND current_setting('ganpro.command',true)<>'company.reverse' THEN RAISE EXCEPTION 'GANPRO_REVERSAL_REQUIRED'; END IF;
  NEW.naturaleza=nature;
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER capital_reversal BEFORE INSERT ON public.asientos_caja FOR EACH ROW EXECUTE FUNCTION public.ganpro_guard_capital_reversal();
CREATE FUNCTION public.ganpro_company_reverse(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=public AS $$
DECLARE movement public.movimientos_capital; loan public.financiamientos; entry public.asientos_caja;
 ts bigint:=(d->>'fecha')::bigint; refund text; payment record; BEGIN
 IF public.ganpro_rol()<>'admin' OR nullif(trim(d->>'motivo'),'') IS NULL THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_assert_open(ts);
 SELECT * INTO movement FROM public.movimientos_capital WHERE id=d->>'id' AND anulado_en IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 SELECT * INTO entry FROM public.asientos_caja WHERE id=movement.asiento_id;
 IF ts<entry.fecha THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
 IF movement.financiamiento_id IS NOT NULL THEN
  SELECT * INTO loan FROM public.financiamientos WHERE id=movement.financiamiento_id;
  IF movement.tipo='PRESTAMO' THEN
   IF loan.saldo<>loan.principal OR EXISTS(SELECT 1 FROM public.movimientos_capital WHERE financiamiento_id=loan.id AND tipo='CAPITAL' AND anulado_en IS NULL)
   THEN RAISE EXCEPTION 'GANPRO_REVERSAL_REQUIRED'; END IF;
   UPDATE public.financiamientos SET anulado_en=ts WHERE id=loan.id;
  ELSE
   IF loan.anulado_en IS NOT NULL OR loan.saldo+movement.capital>loan.principal THEN RAISE EXCEPTION 'GANPRO_REVERSAL_REQUIRED'; END IF;
   UPDATE public.financiamientos SET saldo=saldo+movement.capital WHERE id=loan.id;
  END IF;
 END IF;
 IF movement.interes_documento_id IS NOT NULL THEN
  PERFORM set_config('ganpro.command','finance.reverse',true);
  FOR payment IN SELECT * FROM public.asientos_caja a WHERE a.movimiento_id=movement.interes_documento_id AND reversa_de IS NULL
   AND NOT EXISTS(SELECT 1 FROM public.asientos_caja r WHERE r.reversa_de=a.id) LOOP
   PERFORM public.ganpro_cash_reverse(jsonb_build_object('id',payment.id,'fecha',ts,'motivo',d->>'motivo'));
  END LOOP;
  PERFORM set_config('ganpro.command','finance.void',true);
  PERFORM public.ganpro_finance_void(jsonb_build_object('id',movement.interes_documento_id,'fecha',ts,'motivo',d->>'motivo'));
  PERFORM set_config('ganpro.command','company.reverse',true);
 END IF;
 INSERT INTO public.asientos_caja(cuenta_id,monto,fecha,motivo,actor_id,reversa_de,naturaleza)
 VALUES(entry.cuenta_id,-entry.monto,ts,d->>'motivo',auth.uid(),entry.id,entry.naturaleza) RETURNING id INTO refund;
 UPDATE public.movimientos_capital SET anulado_en=ts WHERE id=movement.id;
 RETURN jsonb_build_object('id',refund,'message','Capital, intereses y caja revertidos con historial');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_guard_capital_reversal(),public.ganpro_company_reverse(jsonb) FROM PUBLIC;
CREATE OR REPLACE FUNCTION public.ganpro_company_funding(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=public AS $$
DECLARE kind text:=d->>'tipo'; amount numeric:=public.ganpro_money(d->>'monto');
 interest numeric:=coalesce((d->>'interes')::numeric,0); ts bigint:=(d->>'fecha')::bigint;
 loan public.financiamientos; entry_id text; loan_id text; result jsonb;
BEGIN
 IF public.ganpro_rol()<>'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_assert_open(ts);
 IF NOT EXISTS(SELECT 1 FROM public.cuentas_caja WHERE id=d->>'cuenta_id' AND fecha_apertura<=ts)
 OR nullif(trim(d->>'motivo'),'') IS NULL OR (kind<>'CAPITAL' AND interest<>0) OR interest<0 OR interest='NaN'::numeric
 THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 IF kind='PRESTAMO' THEN
  IF nullif(trim(d->>'acreedor'),'') IS NULL OR (d->>'vencimiento')::bigint<ts THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
  INSERT INTO public.financiamientos(acreedor,principal,saldo,fecha,vencimiento)
  VALUES(d->>'acreedor',amount,amount,ts,(d->>'vencimiento')::bigint) RETURNING id INTO loan_id;
 ELSIF kind='CAPITAL' THEN
  SELECT * INTO loan FROM public.financiamientos WHERE id=d->>'financiamiento_id';
  IF NOT FOUND OR loan.anulado_en IS NOT NULL OR amount>loan.saldo OR ts<loan.fecha THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
  loan_id=loan.id;
  UPDATE public.financiamientos SET saldo=saldo-amount WHERE id=loan.id;
 ELSIF kind NOT IN('APORTE','RETIRO') OR interest<>0 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT';
 END IF;
 INSERT INTO public.asientos_caja(cuenta_id,monto,fecha,motivo,actor_id,naturaleza)
 VALUES(d->>'cuenta_id',CASE WHEN kind IN('CAPITAL','RETIRO') THEN -amount ELSE amount END,
 ts,d->>'motivo',auth.uid(),kind) RETURNING id INTO entry_id;
 INSERT INTO public.movimientos_capital(financiamiento_id,asiento_id,tipo,capital,interes)
 VALUES(loan_id,entry_id,kind,amount,interest);
 IF interest>0 THEN
  PERFORM set_config('ganpro.command','finance.document',true);
  result=public.ganpro_finance_document(jsonb_build_object('tipo','GASTO','categoria','INTERESES',
   'monto',interest::text,'fecha',ts,'vencimiento',ts,'contraparte',loan.acreedor,
   'descripcion','Intereses de financiamiento '||loan_id,'pagado',interest::text,'cuenta_id',d->>'cuenta_id'));
  UPDATE public.movimientos_capital SET interes_documento_id=result->>'id' WHERE asiento_id=entry_id;
  PERFORM set_config('ganpro.command','company.funding',true);
 END IF;
 RETURN jsonb_build_object('id',entry_id,'message','Movimiento de capital y caja registrados','financiamiento_id',loan_id);
END $$;


-- 20261124000073_funding_treasury.sql / SHA256 30ba1f6e5e0d8ad0c08c607f36ccf8f6615ed46e1b80091bc3b4ed841522e442
ALTER FUNCTION public.ganpro_treasury_snapshot(bigint) RENAME TO ganpro_treasury_snapshot_v62;
CREATE FUNCTION public.ganpro_treasury_snapshot(p_as_of bigint DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE result jsonb; cutoff bigint; commitments jsonb; BEGIN
 result=public.ganpro_treasury_snapshot_v62(p_as_of);
 cutoff=(result->>'as_of')::bigint;
 SELECT coalesce(jsonb_agg(jsonb_build_object('id','capital:'||q.id,'tipo','GASTO','categoria','CAPITAL',
 'fecha',q.fecha,'vencimiento',q.vencimiento,'contraparte',q.acreedor,'descripcion','Capital pendiente del préstamo',
 'comprobante',NULL,'monto',q.principal::text,'pagado',(q.principal-q.pending)::text,'pendiente',q.pending::text)),'[]')
 INTO commitments FROM (
  SELECT f.*,f.principal-coalesce((SELECT sum(m.capital) FROM public.movimientos_capital m
   JOIN public.asientos_caja a ON a.id=m.asiento_id WHERE m.financiamiento_id=f.id AND m.tipo='CAPITAL'
   AND a.fecha<=cutoff AND (m.anulado_en IS NULL OR m.anulado_en>cutoff)),0) pending
  FROM public.financiamientos f WHERE f.fecha<=cutoff AND (f.anulado_en IS NULL OR f.anulado_en>cutoff)
 ) q WHERE q.pending>0;
 RETURN jsonb_set(result,'{documentos}',(result->'documentos')||commitments);
END $$;
REVOKE ALL ON FUNCTION public.ganpro_treasury_snapshot_v62(bigint),public.ganpro_treasury_snapshot(bigint) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.ganpro_treasury_snapshot_v62(bigint) FROM authenticated;
GRANT EXECUTE ON FUNCTION public.ganpro_treasury_snapshot(bigint) TO authenticated;

-- 20261124000074_v1_commands.sql / SHA256 ebdccacc8258a770d1033aa516effa9e6bb52580c4f00b80a8b10c236cae40ab
CREATE OR REPLACE FUNCTION public.ganpro_command(p_name text,p_key uuid,p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE cached public.command_receipts; result jsonb; fingerprint text; BEGIN
 IF public.ganpro_rol()<>'admin' AND p_data->>'pagado' IS NOT NULL
 AND coalesce((p_data->>'pagado')::numeric,0)<>0 THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_lock();
 IF auth.uid() IS NULL OR coalesce(public.ganpro_rol(),'') NOT IN('admin','campo') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF (p_name LIKE 'bank.%' OR p_name IN('inventory.close','config.categories','company.funding','company.reverse','finance.account','finance.settle','finance.transfer','finance.reverse','finance.void','finance.close','finance.adopt')) AND public.ganpro_rol()<>'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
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
 WHEN 'batch' THEN result=public.ganpro_apply_batch(p_data);
 ELSE RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END CASE;
 INSERT INTO public.command_receipts(id,actor_id,command,fingerprint,result) VALUES(p_key,auth.uid(),p_name,fingerprint,result);
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_command(text,uuid,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ganpro_command(text,uuid,jsonb) TO authenticated;

NOTIFY pgrst, 'reload schema';
GRANT SELECT ON public.dispositivos_campo,public.terceros,public.financiamientos,public.movimientos_capital,public.investigaciones TO authenticated;
ALTER TABLE public.command_audit ADD COLUMN device_id uuid DEFAULT nullif(current_setting('ganpro.device',true),'')::uuid;

-- 20261124000075_mobile_health.sql / SHA256 07c64154d08962df14473ad83ac101a12e7853c7820205281bb91a55c2e22b7f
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

-- 20261124000076_management_reads.sql / SHA256 2cbd57c743d13ac07fe10d9b27b8688ac568bdafc5392773ef697b8e7c09fe1b
CREATE FUNCTION public.ganpro_management_sections(p_keys text[]) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=public AS $$
DECLARE result jsonb:='{}'; t text; key_ text; rows_ jsonb; BEGIN
 IF public.ganpro_rol() IS NULL THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF p_keys IS NULL OR NOT p_keys<@ARRAY['insumos','partidas','consumos','ciclos','pastoreo','cierres','bancos','extractos','documentos'] THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 FOR t,key_ IN SELECT * FROM (VALUES('insumos_campo','insumos'),('insumo_partidas','partidas'),('insumo_movimientos','consumos'),
 ('repro_ciclos','ciclos'),('planes_pastoreo','pastoreo'),('inventario_cierres','cierres'),('banco_lineas','bancos'),
 ('banco_extractos','extractos'),('documentos_comprobantes','documentos')) v WHERE column2=ANY(p_keys) LOOP
  EXECUTE format('SELECT coalesce(jsonb_agg(to_jsonb(x)-''path''-''sha256''),''[]'') FROM public.%I x',t) INTO rows_;
  result=result||jsonb_build_object(key_,rows_);
 END LOOP;
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_management_sections(text[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ganpro_management_sections(text[]) TO authenticated;
NOTIFY pgrst, 'reload schema';

-- 20261124000077_capability_compatibility.sql / SHA256 64584f851a7050271f2f906e78aacde5ad1b4fc0fae959bc2a3ed91c4b27bf00
CREATE OR REPLACE FUNCTION public.ganpro_stock_capabilities() RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE dispatcher text; stock_ text; BEGIN
 IF auth.uid() IS NULL OR coalesce(public.ganpro_rol(),'') NOT IN('admin','campo','asesor') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 SELECT pg_get_functiondef('public.ganpro_command(text,uuid,jsonb)'::regprocedure) INTO dispatcher;
 SELECT pg_get_functiondef('public.ganpro_stock_movement(jsonb)'::regprocedure) INTO stock_;
 RETURN jsonb_build_object('version',60,'intake',position('WHEN ''stock.generic''' IN dispatcher)>0 AND to_regprocedure('public.ganpro_stock_generic(jsonb)') IS NOT NULL,'movement',position('jsonb_array_elements_text(d->''animal_ids'')' IN stock_)>0 AND position('desbaste_pct' IN stock_)>0 AND to_regprocedure('public.ganpro_finance_settle_v56(jsonb)') IS NOT NULL AND position('kg_facturados' IN pg_get_functiondef('public.ganpro_finance_document_v66(jsonb)'::regprocedure))>0,'lots',position('WHEN ''stock.lot-save''' IN dispatcher)>0 AND to_regprocedure('public.ganpro_lot_save(jsonb)') IS NOT NULL);
END $$;

NOTIFY pgrst, 'reload schema';

-- 20261124000078_group_health_commands.sql / SHA256 68fbfbb548cfa9baa74d029f495e45b282801d784d8629b8578e78ade3ff879c
CREATE FUNCTION public.ganpro_health_apply_many(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=public AS $$
DECLARE ident text; ids text[]; receipt jsonb; receipts jsonb:='[]'; BEGIN
 IF jsonb_typeof(d->'animal_ids')<>'array' THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 SELECT array_agg(value) INTO ids FROM jsonb_array_elements_text(d->'animal_ids');
 IF coalesce(cardinality(ids),0) NOT BETWEEN 1 AND 1000 OR
 EXISTS(SELECT 1 FROM unnest(ids) value GROUP BY value HAVING count(*)>1) THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 FOREACH ident IN ARRAY ids LOOP
  receipt=public.ganpro_health_apply((d-'animal_ids')||jsonb_build_object('animal_id',ident));
  receipts=receipts||jsonb_build_array(receipt);
 END LOOP;
 RETURN jsonb_build_object('message','Aplicación y destinatarios registrados','aplicaciones',receipts,'cantidad',cardinality(ids));
END $$;
REVOKE ALL ON FUNCTION public.ganpro_health_apply_many(jsonb) FROM PUBLIC;
NOTIFY pgrst, 'reload schema';

-- 20261124000079_company_assets.sql / SHA256 5e1e800b8d52db4153bef4f351675e7c05851dded042a6458b7be5bb4097d47a
CREATE TABLE public.activos_empresa(
 id text PRIMARY KEY DEFAULT gen_random_uuid()::text,nombre text NOT NULL CHECK(length(trim(nombre)) BETWEEN 1 AND 200),
 valor_origen numeric(16,2) NOT NULL CHECK(valor_origen>0),valor_residual numeric(16,2) NOT NULL CHECK(valor_residual>=0 AND valor_residual<=valor_origen),
 vida_util_meses int NOT NULL CHECK(vida_util_meses BETWEEN 1 AND 1200),primer_mes text NOT NULL CHECK(primer_mes~'^\d{4}-(0[1-9]|1[0-2])$'),
 notas text,actor_id uuid NOT NULL REFERENCES public.perfiles(id),created_at bigint NOT NULL DEFAULT public.ganpro_now_ms()
);
ALTER TABLE public.activos_empresa ENABLE ROW LEVEL SECURITY;
CREATE POLICY asset_read ON public.activos_empresa FOR SELECT TO authenticated USING(public.ganpro_rol() IS NOT NULL);
GRANT SELECT ON public.activos_empresa TO authenticated;
CREATE FUNCTION public.ganpro_asset_open(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=public AS $$
DECLARE ident text; first_date bigint; BEGIN
 IF public.ganpro_rol()<>'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF nullif(trim(d->>'nombre'),'') IS NULL OR (d->>'primer_mes') !~'^\d{4}-(0[1-9]|1[0-2])$'
 OR length(d->>'notas')>2000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 first_date=(extract(epoch FROM (((d->>'primer_mes')||'-01')::date::timestamp AT TIME ZONE 'America/Argentina/Buenos_Aires'))*1000)::bigint;
 IF EXISTS(SELECT 1 FROM public.cierres_caja WHERE hasta>=first_date) THEN RAISE EXCEPTION 'GANPRO_CLOSED_PERIOD'; END IF;
 INSERT INTO public.activos_empresa(nombre,valor_origen,valor_residual,vida_util_meses,primer_mes,notas,actor_id)
 VALUES(trim(d->>'nombre'),public.ganpro_money(d->>'valor_origen'),(d->>'valor_residual')::numeric,(d->>'vida_util_meses')::int,d->>'primer_mes',d->>'notas',auth.uid()) RETURNING id INTO ident;
 RETURN jsonb_build_object('id',ident,'message','Activo de apertura y política mensual registrados; caja conservada');
END $$;
CREATE TRIGGER ganpro_audit AFTER INSERT ON public.activos_empresa FOR EACH ROW EXECUTE FUNCTION public.ganpro_audit_row();
REVOKE ALL ON FUNCTION public.ganpro_asset_open(jsonb) FROM PUBLIC;

-- 20261124000080_asset_dispatcher.sql / SHA256 2e09287e221b73adcbc08a39aafbb28281bc3e480613a1e87ec88c0f4d24e23c
CREATE OR REPLACE FUNCTION public.ganpro_command(p_name text,p_key uuid,p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE cached public.command_receipts; result jsonb; fingerprint text; BEGIN
 IF public.ganpro_rol()<>'admin' AND p_data->>'pagado' IS NOT NULL
 AND coalesce((p_data->>'pagado')::numeric,0)<>0 THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_lock();
 IF auth.uid() IS NULL OR coalesce(public.ganpro_rol(),'') NOT IN('admin','campo') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF (p_name LIKE 'bank.%' OR p_name IN('inventory.close','config.categories','company.funding','company.reverse','company.asset-open','finance.account','finance.settle','finance.transfer','finance.reverse','finance.void','finance.close','finance.adopt')) AND public.ganpro_rol()<>'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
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
 WHEN 'batch' THEN result=public.ganpro_apply_batch(p_data);
 ELSE RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END CASE;
 INSERT INTO public.command_receipts(id,actor_id,command,fingerprint,result) VALUES(p_key,auth.uid(),p_name,fingerprint,result);
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_command(text,uuid,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ganpro_command(text,uuid,jsonb) TO authenticated;

NOTIFY pgrst, 'reload schema';

-- 20261124000081_weight_review.sql / SHA256 999ed0822c8562bd9f87c2529346202c38afb4152f3857574e7edddb61ca3e3b
CREATE FUNCTION public.ganpro_weight_review(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=public AS $$
DECLARE weight public.eventos; origin text:=d->>'origen'; BEGIN
 IF public.ganpro_rol()<>'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF origin NOT IN('INDIVIDUAL','COLECTIVO','ESTIMADO') OR nullif(trim(d->>'motivo'),'') IS NULL OR length(d->>'motivo')>1000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 SELECT * INTO weight FROM public.eventos WHERE id=d->>'id' AND tipo IN('PESO_ORIGEN_PENDIENTE','PESO_ESTIMADO','PESAJE');
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 IF weight.server_updated_at IS DISTINCT FROM (d->>'expected_version')::bigint THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 IF weight.valor IS NULL OR weight.valor<=0 OR weight.valor>9999 OR weight.valor='NaN'::float8 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 UPDATE public.eventos SET tipo=CASE WHEN origin='INDIVIDUAL' THEN 'PESAJE' ELSE 'PESO_ESTIMADO' END,
 origen_peso=origin,notas=concat_ws(' · ',notas,'Procedencia revisada: '||(d->>'motivo')) WHERE id=weight.id;
 RETURN jsonb_build_object('id',weight.animal_id,'message','Procedencia del peso revisada con fecha y valor originales');
END $$;
CREATE FUNCTION public.ganpro_guard_weight_update() RETURNS trigger
LANGUAGE plpgsql SET search_path=public AS $$
BEGIN
 IF OLD.tipo IN('PESAJE','PESO_ESTIMADO','PESO_ORIGEN_PENDIENTE') AND
 (NEW.origen_peso IS DISTINCT FROM OLD.origen_peso OR NEW.tipo IS DISTINCT FROM OLD.tipo)
 AND current_setting('ganpro.command',true) IS DISTINCT FROM 'stock.weight-review' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF NEW.tipo='PESAJE' AND (NEW.valor IS NULL OR NEW.valor<=0 OR NEW.valor>9999 OR NEW.valor='NaN'::float8) THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER guard_weight_update BEFORE UPDATE ON public.eventos FOR EACH ROW EXECUTE FUNCTION public.ganpro_guard_weight_update();
REVOKE ALL ON FUNCTION public.ganpro_weight_review(jsonb),public.ganpro_guard_weight_update() FROM PUBLIC;

-- 20261124000082_weight_dispatcher.sql / SHA256 cb200f93f53563bcf374e811adc2e6999b82fd595d17724c041c01cb59eb9c8d
CREATE OR REPLACE FUNCTION public.ganpro_command(p_name text,p_key uuid,p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE cached public.command_receipts; result jsonb; fingerprint text; BEGIN
 IF public.ganpro_rol()<>'admin' AND p_data->>'pagado' IS NOT NULL
 AND coalesce((p_data->>'pagado')::numeric,0)<>0 THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_lock();
 IF auth.uid() IS NULL OR coalesce(public.ganpro_rol(),'') NOT IN('admin','campo') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF (p_name LIKE 'bank.%' OR p_name IN('inventory.close','config.categories','company.funding','company.reverse','company.asset-open','stock.weight-review','finance.account','finance.settle','finance.transfer','finance.reverse','finance.void','finance.close','finance.adopt')) AND public.ganpro_rol()<>'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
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
 WHEN 'batch' THEN result=public.ganpro_apply_batch(p_data);
 ELSE RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END CASE;
 INSERT INTO public.command_receipts(id,actor_id,command,fingerprint,result) VALUES(p_key,auth.uid(),p_name,fingerprint,result);
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_command(text,uuid,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ganpro_command(text,uuid,jsonb) TO authenticated;

CREATE OR REPLACE FUNCTION public.ganpro_v1_capabilities() RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
BEGIN
 IF public.ganpro_rol() IS NULL THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 RETURN jsonb_build_object('version',82,'device_commands',true,'measurements',true,'company',true,'analysis',true);
END $$;
NOTIFY pgrst, 'reload schema';

-- 20261125000083_supabase_runtime_permissions.sql / SHA256 2fee071033ffc02f301da19d3859369da1b364df691582e2d5df675969fc8e24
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

-- 20261219000084_commercial_compensation.sql / SHA256 b1f280dc7fddb70199bcc3faa579147736f1176966f3814436c3a2f07e5c3a6d
CREATE TABLE public.compensaciones_documentos(
 id text PRIMARY KEY DEFAULT gen_random_uuid()::text,
 ingreso_id text REFERENCES public.movimientos_financieros(id),
 retencion_id text REFERENCES public.compensaciones_documentos(id),
 gasto_id text REFERENCES public.movimientos_financieros(id),
 tipo text NOT NULL CHECK(tipo IN('COSTO','RETENCION','APLICACION_RETENCION')),
 monto numeric(16,2) NOT NULL CHECK(monto>0 AND monto<>'NaN'::numeric),
 fecha bigint NOT NULL,motivo text NOT NULL CHECK(length(trim(motivo)) BETWEEN 1 AND 2000),
 concepto text NOT NULL CHECK(length(trim(concepto)) BETWEEN 1 AND 300),
 comprobante text NOT NULL CHECK(length(trim(comprobante)) BETWEEN 1 AND 200),
 anulado_en bigint,motivo_anulacion text,actor_id uuid NOT NULL REFERENCES public.perfiles(id),
 CHECK((tipo='COSTO' AND ingreso_id IS NOT NULL AND gasto_id IS NOT NULL AND retencion_id IS NULL) OR
 (tipo='RETENCION' AND ingreso_id IS NOT NULL AND gasto_id IS NULL AND retencion_id IS NULL) OR
 (tipo='APLICACION_RETENCION' AND ingreso_id IS NULL AND gasto_id IS NOT NULL AND retencion_id IS NOT NULL)),
 CHECK(anulado_en IS NULL OR anulado_en>=fecha)
);
CREATE INDEX compensation_income ON public.compensaciones_documentos(ingreso_id,fecha);
CREATE INDEX compensation_expense ON public.compensaciones_documentos(gasto_id,fecha);
ALTER TABLE public.compensaciones_documentos ENABLE ROW LEVEL SECURITY;
CREATE POLICY compensation_read ON public.compensaciones_documentos FOR SELECT TO authenticated USING(public.ganpro_rol() IS NOT NULL);
GRANT SELECT ON public.compensaciones_documentos TO authenticated;
CREATE TRIGGER ganpro_audit AFTER INSERT OR UPDATE ON public.compensaciones_documentos
 FOR EACH ROW EXECUTE FUNCTION public.ganpro_audit_row();
CREATE FUNCTION public.ganpro_compensated(p_id text,p_until bigint DEFAULT 9223372036854775807)
RETURNS numeric LANGUAGE sql STABLE SET search_path=pg_catalog,public,extensions AS $$
 SELECT coalesce(sum(monto),0) FROM public.compensaciones_documentos
 WHERE (ingreso_id=p_id OR gasto_id=p_id) AND fecha<p_until AND (anulado_en IS NULL OR anulado_en>=p_until)
$$;
ALTER FUNCTION public.ganpro_paid(text,bigint) RENAME TO ganpro_paid_v83;
CREATE FUNCTION public.ganpro_paid(p_id text,p_until bigint DEFAULT 9223372036854775807)
RETURNS numeric LANGUAGE sql STABLE SET search_path=pg_catalog,public,extensions AS $$
 SELECT public.ganpro_paid_v83(p_id,p_until)+public.ganpro_compensated(p_id,p_until)
$$;
CREATE FUNCTION public.ganpro_finance_offset(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
DECLARE income public.movimientos_financieros; expense public.movimientos_financieros;
 amount numeric:=public.ganpro_money(d->>'monto'); ts bigint:=(d->>'fecha')::bigint;
 kind text:=coalesce(d->>'tipo','COSTO'); ident text;
BEGIN
 IF public.ganpro_rol() IS DISTINCT FROM 'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_assert_open(ts);
 SELECT * INTO income FROM public.movimientos_financieros WHERE id=d->>'ingreso_id'
 AND tipo='INGRESO' AND ledger_version=1 AND anulado_en IS NULL AND NOT es_inventario FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 IF ts<coalesce(income.adopcion_fecha,income.fecha) THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
 IF kind='COSTO' THEN
  SELECT * INTO expense FROM public.movimientos_financieros WHERE id=d->>'gasto_id'
  AND tipo='GASTO' AND ledger_version=1 AND anulado_en IS NULL AND NOT es_inventario FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
  IF ts<coalesce(expense.adopcion_fecha,expense.fecha) THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
  IF amount>round(expense.monto::numeric,2)-public.ganpro_paid(expense.id) THEN RAISE EXCEPTION 'GANPRO_INSUFFICIENT_BALANCE'; END IF;
 ELSIF kind<>'RETENCION' OR d->>'gasto_id' IS NOT NULL THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF EXISTS(SELECT 1 FROM public.asientos_caja WHERE movimiento_id IN(income.id,expense.id) AND fecha>ts)
 OR EXISTS(SELECT 1 FROM public.compensaciones_documentos WHERE
 (ingreso_id IN(income.id,expense.id) OR gasto_id IN(income.id,expense.id)) AND greatest(fecha,coalesce(anulado_en,fecha))>ts)
 THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
 IF amount>round(income.monto::numeric,2)-public.ganpro_paid(income.id) THEN RAISE EXCEPTION 'GANPRO_INSUFFICIENT_BALANCE'; END IF;
 INSERT INTO public.compensaciones_documentos(ingreso_id,gasto_id,tipo,monto,fecha,motivo,concepto,comprobante,actor_id)
 VALUES(income.id,expense.id,kind,amount,ts,trim(d->>'motivo'),coalesce(nullif(trim(d->>'concepto'),''),'Compensación de comprobantes'),
 coalesce(nullif(trim(d->>'comprobante'),''),expense.comprobante,'Compensación autorizada'),auth.uid()) RETURNING id INTO ident;
 UPDATE public.movimientos_financieros SET cobrado=public.ganpro_paid(id)>=round(monto::numeric,2),fecha_cobro=ts WHERE id IN(income.id,expense.id);
 RETURN jsonb_build_object('id',ident,'message','Compensación registrada sin movimiento de caja');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_compensated(text,bigint),public.ganpro_paid_v83(text,bigint),
 public.ganpro_paid(text,bigint),public.ganpro_finance_offset(jsonb) FROM PUBLIC,anon,authenticated,service_role;

-- 20261219000085_commercial_liquidation.sql / SHA256 3af0e18bd118df026958e330a8eb380ee6b8979404063c24e4069b8baefd7e2e
CREATE FUNCTION public.ganpro_finance_liquidate(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
DECLARE item jsonb; doc jsonb; result jsonb; ids jsonb:='[]'; sale public.movimientos_financieros;
BEGIN
 IF public.ganpro_rol() IS DISTINCT FROM 'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF jsonb_typeof(d->'items') IS DISTINCT FROM 'array' OR jsonb_array_length(d->'items') NOT BETWEEN 1 AND 30
 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 SELECT * INTO sale FROM public.movimientos_financieros WHERE id=d->>'movimiento_id'
 AND tipo='INGRESO' AND categoria='VENTA' AND ledger_version=1 AND anulado_en IS NULL FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 FOR item IN SELECT * FROM jsonb_array_elements(d->'items') LOOP
  IF item->>'tipo' IS NULL OR item->>'tipo' NOT IN('COSTO','RETENCION')
  OR item->>'categoria' IS NULL OR item->>'categoria' NOT IN('COMISION','FLETE','IMPUESTOS','OTRO')
  OR nullif(trim(item->>'concepto'),'') IS NULL OR nullif(trim(item->>'comprobante'),'') IS NULL
  THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
  doc=NULL;
  IF item->>'tipo'='COSTO' THEN
   doc=public.ganpro_finance_document(jsonb_build_object('tipo','GASTO','categoria',CASE WHEN item->>'categoria'='IMPUESTOS' THEN 'IMPUESTO_VENTA' ELSE item->>'categoria' END,
   'monto',item->>'monto','fecha',d->'fecha','vencimiento',d->'fecha','lote_id',sale.lote_id,
   'contraparte',sale.contraparte,'tercero_id',sale.tercero_id,'descripcion',item->>'concepto',
   'comprobante',item->>'comprobante'));
  END IF;
  result=public.ganpro_finance_offset(jsonb_build_object('ingreso_id',sale.id,'gasto_id',doc->>'id',
   'tipo',item->>'tipo','monto',item->>'monto','fecha',d->'fecha','motivo',d->>'motivo',
   'concepto',item->>'concepto','comprobante',item->>'comprobante'));
  ids=ids||jsonb_build_array(result->>'id');
 END LOOP;
 RETURN jsonb_build_object('id',sale.id,'compensaciones',ids,'message','Liquidación registrada: costos y créditos retenidos separados; caja conservada');
END $$;
CREATE FUNCTION public.ganpro_offset_reverse(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
DECLARE row_ public.compensaciones_documentos; ts bigint:=(d->>'fecha')::bigint;
BEGIN
 IF public.ganpro_rol() IS DISTINCT FROM 'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_assert_open(ts);
 SELECT * INTO row_ FROM public.compensaciones_documentos WHERE id=d->>'id' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 IF row_.anulado_en IS NOT NULL THEN RAISE EXCEPTION 'GANPRO_ALREADY_REVERSED'; END IF;
 IF EXISTS(SELECT 1 FROM public.compensaciones_documentos WHERE retencion_id=row_.id AND anulado_en IS NULL) THEN RAISE EXCEPTION 'GANPRO_REVERSAL_REQUIRED'; END IF;
 IF ts<row_.fecha THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
 IF nullif(trim(d->>'motivo'),'') IS NULL OR length(d->>'motivo')>2000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 UPDATE public.compensaciones_documentos SET anulado_en=ts,motivo_anulacion=d->>'motivo' WHERE id=row_.id;
 UPDATE public.movimientos_financieros SET cobrado=public.ganpro_paid(id)>=round(monto::numeric,2),fecha_cobro=ts
 WHERE id IN(row_.ingreso_id,row_.gasto_id);
 RETURN jsonb_build_object('id',row_.id,'message','Compensación revertida; documentos reabiertos sin modificar caja');
END $$;
ALTER FUNCTION public.ganpro_finance_settle(jsonb) RENAME TO ganpro_finance_settle_v83;
CREATE FUNCTION public.ganpro_finance_settle(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
BEGIN
 IF EXISTS(SELECT 1 FROM public.compensaciones_documentos WHERE
 (ingreso_id=d->>'movimiento_id' OR gasto_id=d->>'movimiento_id')
 AND greatest(fecha,coalesce(anulado_en,fecha))>(d->>'fecha')::bigint)
 THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
 RETURN public.ganpro_finance_settle_v83(d);
END $$;
REVOKE ALL ON FUNCTION public.ganpro_finance_liquidate(jsonb),public.ganpro_offset_reverse(jsonb),
 public.ganpro_finance_settle_v83(jsonb),public.ganpro_finance_settle(jsonb),
 public.ganpro_ledger_snapshot(text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.ganpro_ledger_snapshot(text) TO authenticated;
CREATE FUNCTION public.ganpro_retention_use(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
DECLARE credit public.compensaciones_documentos; expense public.movimientos_financieros;
 amount numeric:=public.ganpro_money(d->>'monto'); ts bigint:=(d->>'fecha')::bigint; used numeric; ident text;
BEGIN
 IF public.ganpro_rol() IS DISTINCT FROM 'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_assert_open(ts);
 SELECT * INTO credit FROM public.compensaciones_documentos WHERE id=d->>'retencion_id' AND tipo='RETENCION' AND anulado_en IS NULL FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 SELECT * INTO expense FROM public.movimientos_financieros WHERE id=d->>'gasto_id' AND tipo='GASTO'
 AND categoria='IMPUESTOS' AND ledger_version=1 AND anulado_en IS NULL AND NOT es_inventario FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 IF ts<greatest(credit.fecha,coalesce(expense.adopcion_fecha,expense.fecha))
 OR EXISTS(SELECT 1 FROM public.asientos_caja WHERE movimiento_id=expense.id AND fecha>ts)
 OR EXISTS(SELECT 1 FROM public.compensaciones_documentos WHERE
 (retencion_id=credit.id OR gasto_id=expense.id) AND greatest(fecha,coalesce(anulado_en,fecha))>ts)
 THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
 SELECT coalesce(sum(monto),0) INTO used FROM public.compensaciones_documentos WHERE retencion_id=credit.id AND anulado_en IS NULL;
 IF amount>credit.monto-used OR amount>round(expense.monto::numeric,2)-public.ganpro_paid(expense.id) THEN RAISE EXCEPTION 'GANPRO_INSUFFICIENT_BALANCE'; END IF;
 IF nullif(trim(d->>'motivo'),'') IS NULL OR length(d->>'motivo')>2000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 INSERT INTO public.compensaciones_documentos(gasto_id,retencion_id,tipo,monto,fecha,motivo,concepto,comprobante,actor_id)
 VALUES(expense.id,credit.id,'APLICACION_RETENCION',amount,ts,d->>'motivo','Aplicación de crédito fiscal',credit.comprobante,auth.uid()) RETURNING id INTO ident;
 UPDATE public.movimientos_financieros SET cobrado=public.ganpro_paid(id)>=round(monto::numeric,2),fecha_cobro=ts WHERE id=expense.id;
 RETURN jsonb_build_object('id',ident,'message','Crédito aplicado a la obligación fiscal; caja conservada');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_retention_use(jsonb) FROM PUBLIC,anon,authenticated,service_role;

-- 20261219000086_analysis_versions.sql / SHA256 d96511592ae5db97cbcce8fa7056d9600b5573c8821fc2256f8df90aec8e692e
CREATE OR REPLACE FUNCTION public.ganpro_analysis_save(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
DECLARE from_ts bigint:=(d->>'desde')::bigint; to_ts bigint:=(d->>'hasta')::bigint; ident text;
 snap jsonb; sources jsonb:=coalesce(d->'fuentes','[]'); parent public.investigaciones; BEGIN
 IF d->>'parent_id' IS NOT NULL THEN
  SELECT * INTO parent FROM public.investigaciones WHERE id=d->>'parent_id';
  IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
  IF EXISTS(SELECT 1 FROM public.investigaciones WHERE parent_id=parent.id) THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 END IF;
 IF coalesce(d->>'corte','ACTUALIZAR') NOT IN('CONSERVAR','ACTUALIZAR') OR (d->>'corte'='CONSERVAR' AND parent.id IS NULL) THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF nullif(trim(d->>'titulo'),'') IS NULL OR length(d->>'titulo')>200
 OR nullif(trim(d->>'pregunta'),'') IS NULL OR length(d->>'pregunta')>3000
 OR nullif(trim(d->>'metodo'),'') IS NULL OR length(d->>'metodo')>3000 OR length(d->>'conclusion')>5000
 OR from_ts IS NULL OR to_ts IS NULL OR from_ts>to_ts
 OR jsonb_typeof(sources)<>'array' OR jsonb_array_length(sources)>30
 OR jsonb_typeof(coalesce(d->'supuestos','{}'))<>'object' OR octet_length(d::text)>60000
 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(sources) src WHERE src->>'url' IS NULL OR src->>'url'!~'^https?://' OR nullif(trim(src->>'titulo'),'') IS NULL OR length(src->>'titulo')>300)
 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF d->>'lote_id' IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.lotes WHERE id=d->>'lote_id') THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 SELECT jsonb_build_object('version',1,'corte',public.ganpro_now_ms(),
 'animals',(SELECT coalesce(jsonb_agg(jsonb_build_object('id',id,'categoria',categoria,'estado',estado,'peso_actual',peso_actual,'lote_id',lote_id)),'[]')
 FROM public.animals WHERE estado='ACTIVO' AND (d->>'lote_id' IS NULL OR lote_id=d->>'lote_id')),
 'documentos',(SELECT coalesce(jsonb_agg(jsonb_build_object('id',id,'tipo',tipo,'categoria',categoria,'monto',monto,'fecha',fecha,'es_capital',es_capital,'lote_id',lote_id,'tercero_id',tercero_id)),'[]')
 FROM public.movimientos_financieros WHERE fecha BETWEEN from_ts AND to_ts AND anulado_en IS NULL AND NOT es_inventario AND (d->>'lote_id' IS NULL OR lote_id=d->>'lote_id')),
 'precios',(SELECT coalesce(jsonb_agg(to_jsonb(p)),'[]') FROM (SELECT * FROM public.precios_mercado WHERE fecha<=public.ganpro_now_ms() ORDER BY fecha DESC LIMIT 1) p))
 INTO snap;
 IF d->>'corte'='CONSERVAR' THEN snap=parent.snapshot;
 ELSE
  snap=snap||jsonb_build_object('version',2,'contrato',(public.ganpro_v1_capabilities()->'version'),'alcance','Stock y lotes actuales; documentos del período; antecedentes de peso de hasta 90 días anteriores.',
  'pesos',(SELECT coalesce(jsonb_agg(to_jsonb(e)),'[]') FROM public.eventos e JOIN public.animals a ON a.id=e.animal_id
   WHERE e.tipo IN('PESAJE','PESO_ESTIMADO','PESO_ORIGEN_PENDIENTE','PESAJE_INCOMPLETO','PESAJE_DESCARTADO')
   AND e.timestamp BETWEEN greatest(1,from_ts-7776000000) AND least(to_ts,(snap->>'corte')::bigint)
   AND (d->>'lote_id' IS NULL OR a.lote_id=d->>'lote_id')),
  'tesoreria',public.ganpro_treasury_snapshot((snap->>'corte')::bigint),
  'activos',(SELECT coalesce(jsonb_agg(to_jsonb(a)),'[]') FROM public.activos_empresa a),
  'historial_activos',(SELECT coalesce(jsonb_agg(to_jsonb(a)),'[]') FROM public.activo_eventos a),
  'manejo',public.ganpro_management_sections(ARRAY['insumos','consumos','ciclos','pastoreo','cierres']));
 END IF;
 INSERT INTO public.investigaciones(parent_id,titulo,pregunta,metodo,conclusion,filtros,supuestos,fuentes,snapshot,actor_id)
 VALUES(d->>'parent_id',d->>'titulo',d->>'pregunta',d->>'metodo',d->>'conclusion',
 CASE WHEN d->>'corte'='CONSERVAR' THEN parent.filtros ELSE jsonb_build_object('desde',from_ts,'hasta',to_ts,'lote_id',d->>'lote_id') END,coalesce(d->'supuestos','{}'),sources,snap,auth.uid())
 RETURNING id INTO ident;
 RETURN jsonb_build_object('id',ident,'message','Análisis y datos de origen conservados');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_analysis_save(jsonb) FROM PUBLIC,anon,authenticated,service_role;
-- Aggregate once per cut, rather than execute paid/compensated queries for each document.
CREATE FUNCTION public.ganpro_finance_documents(p_until bigint) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog,public,extensions AS $$
 WITH offsets AS(
  SELECT ingreso_id id,monto FROM public.compensaciones_documentos WHERE ingreso_id IS NOT NULL AND fecha<p_until AND (anulado_en IS NULL OR anulado_en>=p_until)
  UNION ALL SELECT gasto_id,monto FROM public.compensaciones_documentos WHERE gasto_id IS NOT NULL AND fecha<p_until AND (anulado_en IS NULL OR anulado_en>=p_until)
 ), compensated AS(SELECT id,sum(monto) amount FROM offsets GROUP BY id),
 cash AS(SELECT movimiento_id,abs(sum(monto)) amount FROM public.asientos_caja WHERE fecha<p_until AND movimiento_id IS NOT NULL GROUP BY movimiento_id)
 SELECT coalesce(jsonb_agg(jsonb_build_object('id',m.id,'tipo',m.tipo,'categoria',m.categoria,'fecha',m.fecha,
 'vencimiento',m.vencimiento,'contraparte',m.contraparte,'descripcion',m.descripcion,'comprobante',m.comprobante,
 'monto',round(m.monto::numeric,2)::text,'metodo_pago',m.metodo_pago,'plazo_dias',m.plazo_dias,'condiciones',m.condiciones,
 'pagado',(m.saldo_previo_conciliado+coalesce(c.amount,0)+coalesce(o.amount,0))::text,
 'pagado_caja',(m.saldo_previo_conciliado+coalesce(c.amount,0))::text,'compensado',coalesce(o.amount,0)::text,
 'pendiente',(round(m.monto::numeric,2)-m.saldo_previo_conciliado-coalesce(c.amount,0)-coalesce(o.amount,0))::text)
 ORDER BY m.fecha DESC,m.id),'[]') FROM public.movimientos_financieros m
 LEFT JOIN compensated o ON o.id=m.id LEFT JOIN cash c ON c.movimiento_id=m.id
 WHERE m.ledger_version=1 AND coalesce(m.adopcion_fecha,m.fecha)<p_until AND (m.anulado_en IS NULL OR m.anulado_en>=p_until)
$$;
CREATE OR REPLACE FUNCTION public.ganpro_ledger_snapshot(p_month text) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,extensions AS $$
DECLARE start_ms bigint;end_ms bigint;cutoff bigint;accounts jsonb;docs jsonb;entries jsonb;totals jsonb;legacy jsonb;offsets jsonb;
BEGIN
 IF auth.uid() IS NULL OR public.ganpro_rol() IS NULL THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF p_month IS NULL OR p_month!~'^\d{4}-(0[1-9]|1[0-2])$' THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 PERFORM public.ganpro_lock();
 start_ms=extract(epoch FROM ((p_month||'-01')::date::timestamp AT TIME ZONE 'America/Argentina/Buenos_Aires'))*1000;
 end_ms=extract(epoch FROM (((p_month||'-01')::date+interval '1 month')::timestamp AT TIME ZONE 'America/Argentina/Buenos_Aires'))*1000;
 cutoff=least(end_ms,extract(epoch FROM (((clock_timestamp() AT TIME ZONE 'America/Argentina/Buenos_Aires')::date)::timestamp AT TIME ZONE 'America/Argentina/Buenos_Aires'))*1000);
 docs=public.ganpro_finance_documents(end_ms);
 SELECT coalesce(jsonb_agg(jsonb_build_object('id',id,'nombre',nombre,'saldo',saldo::text,'fecha_apertura',fecha_apertura) ORDER BY nombre),'[]') INTO accounts
 FROM(SELECT c.id,c.nombre,c.fecha_apertura,c.saldo_inicial+coalesce(sum(a.monto),0) saldo FROM public.cuentas_caja c
 LEFT JOIN public.asientos_caja a ON a.cuenta_id=c.id AND a.fecha<end_ms WHERE c.fecha_apertura<end_ms GROUP BY c.id) q;
 SELECT coalesce(jsonb_agg(jsonb_build_object('id',id,'cuenta_id',cuenta_id,'movimiento_id',movimiento_id,'transferencia_id',transferencia_id,
 'reversa_de',reversa_de,'monto',monto::text,'fecha',fecha,'motivo',motivo,'metodo_pago',metodo_pago) ORDER BY fecha DESC,created_at DESC,id),'[]')
 INTO entries FROM public.asientos_caja WHERE fecha<end_ms;
 SELECT jsonb_build_object('saldo',coalesce((SELECT sum((v->>'saldo')::numeric) FROM jsonb_array_elements(accounts) v),0)::text,
 'por_cobrar',coalesce(sum((v->>'pendiente')::numeric) FILTER(WHERE v->>'tipo'='INGRESO'),0)::text,
 'por_pagar',coalesce(sum((v->>'pendiente')::numeric) FILTER(WHERE v->>'tipo'='GASTO'),0)::text,
 'cobros_vencidos',coalesce(sum((v->>'pendiente')::numeric) FILTER(WHERE v->>'tipo'='INGRESO' AND (v->>'vencimiento')::bigint<cutoff),0)::text,
 'pagos_vencidos',coalesce(sum((v->>'pendiente')::numeric) FILTER(WHERE v->>'tipo'='GASTO' AND (v->>'vencimiento')::bigint<cutoff),0)::text)
 INTO totals FROM jsonb_array_elements(docs) v;
 SELECT totals||jsonb_build_object('cobros',coalesce(sum(monto) FILTER(WHERE monto>0 AND naturaleza='OPERATIVO'),0)::text,
 'pagos',(-coalesce(sum(monto) FILTER(WHERE monto<0 AND naturaleza='OPERATIVO'),0))::text,
 'flujo',coalesce(sum(monto),0)::text) INTO totals FROM public.asientos_caja WHERE fecha>=start_ms AND fecha<end_ms AND transferencia_id IS NULL;
 SELECT jsonb_build_object('cantidad',count(*),'monto',coalesce(sum(monto::numeric),0)::text,
 'filas',(SELECT coalesce(jsonb_agg(x),'[]') FROM(SELECT id,tipo,descripcion,fecha,monto::text FROM public.movimientos_financieros WHERE ledger_version=0 ORDER BY fecha DESC,id LIMIT 100) x))
 INTO legacy FROM public.movimientos_financieros WHERE ledger_version=0;
 SELECT coalesce(jsonb_agg(to_jsonb(c)||jsonb_build_object('monto',monto::text) ORDER BY fecha DESC,id),'[]') INTO offsets
 FROM public.compensaciones_documentos c WHERE fecha<end_ms;
 RETURN jsonb_build_object('mes',p_month,'cuentas',accounts,'documentos',docs,'asientos',entries,'totales',totals,'anteriores',legacy,'compensaciones',offsets);
END $$;
CREATE OR REPLACE FUNCTION public.ganpro_treasury_snapshot_v62(p_as_of bigint DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,extensions AS $$
DECLARE cash numeric;
BEGIN
 IF auth.uid() IS NULL OR public.ganpro_rol() IS NULL THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 p_as_of=coalesce(p_as_of,(extract(epoch FROM clock_timestamp())*1000)::bigint);
 IF p_as_of<0 OR p_as_of>(extract(epoch FROM clock_timestamp())*1000)::bigint THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 PERFORM public.ganpro_lock();
 SELECT coalesce(sum(c.saldo_inicial+coalesce((SELECT sum(a.monto) FROM public.asientos_caja a WHERE a.cuenta_id=c.id AND a.fecha<=p_as_of),0)),0)
 INTO cash FROM public.cuentas_caja c WHERE c.fecha_apertura<=p_as_of;
 RETURN jsonb_build_object('as_of',p_as_of,'saldo',cash::text,'documentos',public.ganpro_finance_documents(p_as_of+1));
END $$;
REVOKE ALL ON FUNCTION public.ganpro_finance_documents(bigint),public.ganpro_ledger_snapshot(text),public.ganpro_treasury_snapshot_v62(bigint) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.ganpro_ledger_snapshot(text) TO authenticated;

-- 20261219000087_versioned_budgets.sql / SHA256 f57b11e4f98a402a2d53bb828db1d5e8ad4bc8a29ffb7bae5b89d81c061b7b42
CREATE TABLE public.presupuestos_empresa(
 id text PRIMARY KEY DEFAULT gen_random_uuid()::text,parent_id text UNIQUE REFERENCES public.presupuestos_empresa(id),
 titulo text NOT NULL,lote_id text REFERENCES public.lotes(id),notas text NOT NULL,lineas jsonb NOT NULL,
 fecha bigint NOT NULL DEFAULT public.ganpro_now_ms(),actor_id uuid NOT NULL REFERENCES public.perfiles(id)
);
ALTER TABLE public.presupuestos_empresa ENABLE ROW LEVEL SECURITY;
CREATE POLICY budget_read ON public.presupuestos_empresa FOR SELECT TO authenticated USING(public.ganpro_rol() IS NOT NULL);
GRANT SELECT ON public.presupuestos_empresa TO authenticated;
CREATE TRIGGER ganpro_audit AFTER INSERT ON public.presupuestos_empresa FOR EACH ROW EXECUTE FUNCTION public.ganpro_audit_row();
CREATE FUNCTION public.ganpro_budget_save(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
DECLARE item jsonb; lines jsonb:='[]'; amount numeric; ident text;
BEGIN
 IF public.ganpro_rol() IS DISTINCT FROM 'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF nullif(trim(d->>'titulo'),'') IS NULL OR length(d->>'titulo')>200
 OR nullif(trim(d->>'notas'),'') IS NULL OR length(d->>'notas')>3000
 OR jsonb_typeof(d->'lineas') IS DISTINCT FROM 'array' OR jsonb_array_length(d->'lineas') NOT BETWEEN 1 AND 120
 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF d->>'lote_id' IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.lotes WHERE id=d->>'lote_id') THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 IF d->>'parent_id' IS NOT NULL THEN
  IF NOT EXISTS(SELECT 1 FROM public.presupuestos_empresa WHERE id=d->>'parent_id') THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
  IF EXISTS(SELECT 1 FROM public.presupuestos_empresa WHERE parent_id=d->>'parent_id') THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 END IF;
 FOR item IN SELECT * FROM jsonb_array_elements(d->'lineas') LOOP
  IF item->>'mes' IS NULL OR item->>'mes'!~'^\d{4}-(0[1-9]|1[0-2])$'
  OR item->>'tipo' IS NULL OR item->>'tipo' NOT IN('INGRESO','GASTO')
  OR item->>'unidad' IS NULL OR item->>'unidad' NOT IN('KG','CABEZA','IMPORTE')
  OR nullif(trim(item->>'categoria'),'') IS NULL OR length(item->>'categoria')>100
  THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
  amount=round(public.ganpro_money(item->>'cantidad')*public.ganpro_money(item->>'precio'),2);
  IF amount<=0 OR amount>999999999999.99 OR (item->>'unidad'='CABEZA' AND mod((item->>'cantidad')::numeric,1)<>0) OR (item->>'unidad'='IMPORTE' AND (item->>'cantidad')::numeric<>1)
  OR EXISTS(SELECT 1 FROM jsonb_array_elements(lines) prior WHERE prior->>'mes'=item->>'mes'
   AND prior->>'tipo'=item->>'tipo' AND prior->>'categoria'=upper(trim(item->>'categoria')))
  THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
  lines=lines||jsonb_build_array(jsonb_build_object('mes',item->>'mes','tipo',item->>'tipo',
   'categoria',upper(trim(item->>'categoria')),'unidad',item->>'unidad','cantidad',item->>'cantidad',
   'precio',item->>'precio','monto',amount::text));
 END LOOP;
 INSERT INTO public.presupuestos_empresa(parent_id,titulo,lote_id,notas,lineas,actor_id)
 VALUES(d->>'parent_id',trim(d->>'titulo'),d->>'lote_id',trim(d->>'notas'),lines,auth.uid()) RETURNING id INTO ident;
 RETURN jsonb_build_object('id',ident,'message','Presupuesto conservado sin generar operaciones ni modificar versiones anteriores');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_budget_save(jsonb) FROM PUBLIC,anon,authenticated,service_role;

-- 20261219000088_asset_lifecycle.sql / SHA256 84d7da7b79148ceeae17b3e917240db3ec59e3770e959f25cde8811e53e80dee
ALTER TABLE public.activos_empresa ADD COLUMN movimiento_id text REFERENCES public.movimientos_financieros(id),
 ADD COLUMN fecha_adquisicion bigint,ADD COLUMN anulado_en bigint,
 ADD COLUMN server_updated_at bigint NOT NULL DEFAULT public.ganpro_next_sync_ms();
ALTER TABLE public.movimientos_financieros ADD COLUMN es_capital boolean NOT NULL DEFAULT false;
CREATE TABLE public.activo_eventos(
 id text PRIMARY KEY DEFAULT gen_random_uuid()::text,activo_id text NOT NULL REFERENCES public.activos_empresa(id),
 tipo text NOT NULL CHECK(tipo IN('REVALUACION','VENTA','BAJA')),fecha bigint NOT NULL,
 notas text NOT NULL CHECK(length(trim(notas)) BETWEEN 1 AND 2000),
 valor_origen numeric(16,2),valor_residual numeric(16,2),vida_util_meses int,primer_mes text,
 valor_libro numeric(16,2) NOT NULL,importe numeric(16,2) NOT NULL DEFAULT 0,resultado numeric(16,2) NOT NULL DEFAULT 0,
 movimiento_id text REFERENCES public.movimientos_financieros(id),anulado_en bigint,
 actor_id uuid NOT NULL REFERENCES public.perfiles(id),created_at bigint NOT NULL DEFAULT public.ganpro_now_ms()
);
CREATE INDEX asset_events_order ON public.activo_eventos(activo_id,fecha,id);
ALTER TABLE public.activo_eventos ENABLE ROW LEVEL SECURITY;
CREATE POLICY asset_event_read ON public.activo_eventos FOR SELECT TO authenticated USING(public.ganpro_rol() IS NOT NULL);
GRANT SELECT ON public.activo_eventos TO authenticated;
CREATE TRIGGER ganpro_audit AFTER INSERT OR UPDATE ON public.activo_eventos FOR EACH ROW EXECUTE FUNCTION public.ganpro_audit_row();
DROP TRIGGER ganpro_audit ON public.activos_empresa;
CREATE TRIGGER ganpro_audit AFTER INSERT OR UPDATE ON public.activos_empresa FOR EACH ROW EXECUTE FUNCTION public.ganpro_audit_row();
CREATE FUNCTION public.ganpro_asset_book(p_id text,p_at bigint) RETURNS numeric
LANGUAGE plpgsql STABLE SET search_path=pg_catalog,public,extensions AS $$
DECLARE asset public.activos_empresa; phase public.activo_eventos; value_ numeric; residual numeric;
 life int; first_ date; at_ date; months int; basis numeric;
BEGIN
 SELECT * INTO asset FROM public.activos_empresa WHERE id=p_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 IF asset.anulado_en<=p_at OR asset.fecha_adquisicion>p_at THEN RETURN 0; END IF;
 IF EXISTS(SELECT 1 FROM public.activo_eventos WHERE activo_id=p_id AND tipo IN('VENTA','BAJA')
 AND fecha<=p_at AND (anulado_en IS NULL OR anulado_en>p_at)) THEN RETURN 0; END IF;
 value_=asset.valor_origen;residual=asset.valor_residual;life=asset.vida_util_meses;first_=(asset.primer_mes||'-01')::date;
 SELECT * INTO phase FROM public.activo_eventos WHERE activo_id=p_id AND tipo='REVALUACION'
 AND fecha<=p_at AND (anulado_en IS NULL OR anulado_en>p_at) ORDER BY fecha DESC,id DESC LIMIT 1;
 IF FOUND THEN value_=phase.valor_origen;residual=phase.valor_residual;life=phase.vida_util_meses;first_=(phase.primer_mes||'-01')::date; END IF;
 at_=(to_timestamp((p_at+1)/1000.0) AT TIME ZONE 'America/Argentina/Buenos_Aires')::date;
 months=greatest(0,least(life,(extract(year FROM at_)::int-extract(year FROM first_)::int)*12+extract(month FROM at_)::int-extract(month FROM first_)::int));
 basis=value_-residual;
 RETURN value_-CASE WHEN months=life THEN basis ELSE trunc(basis/life,2)*months END;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_asset_book(text,bigint) FROM PUBLIC,anon,authenticated,service_role;

-- 20261219000089_asset_purchase_revalue.sql / SHA256 716767d90e17464c397cf7411abbd05cc8e39d16b16e4c1e779bab3f666e9879
CREATE FUNCTION public.ganpro_asset_purchase(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
DECLARE asset jsonb; doc jsonb; ts bigint:=(d->>'fecha')::bigint; month_ text;
BEGIN
 IF public.ganpro_rol() IS DISTINCT FROM 'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_assert_open(ts);
 month_=to_char(to_timestamp(ts/1000.0) AT TIME ZONE 'America/Argentina/Buenos_Aires','YYYY-MM');
 IF d->>'primer_mes'<month_ OR nullif(trim(d->>'comprobante'),'') IS NULL OR d->>'tercero_id' IS NULL
 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 asset=public.ganpro_asset_open(d);
 PERFORM set_config('ganpro.command','finance.document',true);
 doc=public.ganpro_finance_document(d||jsonb_build_object('tipo','GASTO','categoria','ACTIVO',
 'monto',d->>'valor_origen','descripcion','Compra de activo: '||(d->>'nombre')));
 UPDATE public.movimientos_financieros SET es_capital=true WHERE id=doc->>'id';
 PERFORM set_config('ganpro.command','company.asset-purchase',true);
 UPDATE public.activos_empresa SET movimiento_id=doc->>'id',fecha_adquisicion=ts,
 server_updated_at=public.ganpro_next_sync_ms() WHERE id=asset->>'id';
 RETURN asset||jsonb_build_object('documento_id',doc->>'id','message','Compra, activo, obligación y pago confirmado registrados juntos');
END $$;
CREATE FUNCTION public.ganpro_asset_revalue(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
DECLARE asset public.activos_empresa; first_ bigint; value_ numeric:=public.ganpro_money(d->>'valor_origen');
 residual numeric:=(d->>'valor_residual')::numeric; life int:=(d->>'vida_util_meses')::int; book numeric; ident text;
BEGIN
 IF public.ganpro_rol() IS DISTINCT FROM 'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 SELECT * INTO asset FROM public.activos_empresa WHERE id=d->>'id' FOR UPDATE;
 IF NOT FOUND OR asset.anulado_en IS NOT NULL THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 IF asset.server_updated_at IS DISTINCT FROM (d->>'expected_version')::bigint THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 IF d->>'primer_mes' IS NULL OR d->>'primer_mes'!~'^\d{4}-(0[1-9]|1[0-2])$'
 OR d->>'primer_mes'<asset.primer_mes OR residual IS NULL OR residual<0 OR residual>value_ OR life IS NULL OR life NOT BETWEEN 1 AND 1200
 OR nullif(trim(d->>'notas'),'') IS NULL OR length(d->>'notas')>2000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 first_=(extract(epoch FROM (((d->>'primer_mes')||'-01')::date::timestamp AT TIME ZONE 'America/Argentina/Buenos_Aires'))*1000)::bigint;
 PERFORM public.ganpro_assert_open(first_);
 IF first_<coalesce(asset.fecha_adquisicion,0) OR EXISTS(SELECT 1 FROM public.activo_eventos WHERE activo_id=asset.id
 AND anulado_en IS NULL AND (tipo IN('VENTA','BAJA') OR fecha>=first_)) THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
 book=public.ganpro_asset_book(asset.id,first_-1);
 INSERT INTO public.activo_eventos(activo_id,tipo,fecha,notas,valor_origen,valor_residual,vida_util_meses,primer_mes,valor_libro,importe,resultado,actor_id)
 VALUES(asset.id,'REVALUACION',first_,d->>'notas',value_,residual,life,d->>'primer_mes',book,value_-book,0,auth.uid()) RETURNING id INTO ident;
 UPDATE public.activos_empresa SET server_updated_at=public.ganpro_next_sync_ms() WHERE id=asset.id;
 RETURN jsonb_build_object('id',ident,'message','Nueva valuación y política conservadas desde el mes elegido; sin ingreso ni caja ficticios');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_asset_purchase(jsonb),public.ganpro_asset_revalue(jsonb) FROM PUBLIC,anon,authenticated,service_role;

-- 20261219000090_asset_disposal_corrections.sql / SHA256 3fe81d474db1a0a2515a2e11ba80f40db328fb92f228329050826da881dbebce
CREATE FUNCTION public.ganpro_asset_dispose(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
DECLARE asset public.activos_empresa; ts bigint:=(d->>'fecha')::bigint; ident text;
 amount numeric:=coalesce((d->>'monto')::numeric,0); book numeric; doc jsonb; kind text:=d->>'tipo';
BEGIN
 IF public.ganpro_rol() IS DISTINCT FROM 'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_assert_open(ts);
 SELECT * INTO asset FROM public.activos_empresa WHERE id=d->>'id' AND anulado_en IS NULL FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 IF asset.server_updated_at IS DISTINCT FROM (d->>'expected_version')::bigint THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 IF kind IS NULL OR kind NOT IN('VENTA','BAJA') OR amount IS NULL OR amount='NaN'::numeric OR amount<0
 OR (kind='BAJA' AND amount<>0) OR nullif(trim(d->>'notas'),'') IS NULL OR length(d->>'notas')>2000
 OR nullif(trim(d->>'comprobante'),'') IS NULL THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF ts<coalesce(asset.fecha_adquisicion,(extract(epoch FROM ((asset.primer_mes||'-01')::date::timestamp AT TIME ZONE 'America/Argentina/Buenos_Aires'))*1000)::bigint)
 OR EXISTS(SELECT 1 FROM public.activo_eventos WHERE activo_id=asset.id AND anulado_en IS NULL
 AND (tipo IN('VENTA','BAJA') OR fecha>ts)) THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
 book=public.ganpro_asset_book(asset.id,ts);
 IF kind='VENTA' THEN
  PERFORM public.ganpro_money(d->>'monto');
  IF d->>'tercero_id' IS NULL THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
  PERFORM set_config('ganpro.command','finance.document',true);
  doc=public.ganpro_finance_document(d||jsonb_build_object('tipo','INGRESO','categoria','VENTA_ACTIVO',
   'descripcion','Venta de activo: '||asset.nombre));
  UPDATE public.movimientos_financieros SET es_capital=true WHERE id=doc->>'id';
  PERFORM set_config('ganpro.command','company.asset-dispose',true);
 END IF;
 INSERT INTO public.activo_eventos(activo_id,tipo,fecha,notas,valor_libro,importe,resultado,movimiento_id,actor_id)
 VALUES(asset.id,kind,ts,d->>'notas'||' · respaldo: '||(d->>'comprobante'),book,amount,amount-book,doc->>'id',auth.uid()) RETURNING id INTO ident;
 UPDATE public.activos_empresa SET server_updated_at=public.ganpro_next_sync_ms() WHERE id=asset.id;
 RETURN jsonb_build_object('id',ident,'message','Baja patrimonial y resultado registrados; el cobro se registra por separado');
END $$;
CREATE FUNCTION public.ganpro_asset_reverse(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
DECLARE event_ public.activo_eventos; asset public.activos_empresa; ts bigint:=(d->>'fecha')::bigint;
BEGIN
 IF public.ganpro_rol() IS DISTINCT FROM 'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_assert_open(ts);
 SELECT * INTO event_ FROM public.activo_eventos WHERE id=d->>'id' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 IF event_.anulado_en IS NOT NULL THEN RAISE EXCEPTION 'GANPRO_ALREADY_REVERSED'; END IF;
 SELECT * INTO asset FROM public.activos_empresa WHERE id=event_.activo_id FOR UPDATE;
 IF asset.server_updated_at IS DISTINCT FROM (d->>'expected_version')::bigint THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 PERFORM public.ganpro_assert_open(event_.fecha);
 IF ts<event_.fecha OR EXISTS(SELECT 1 FROM public.activo_eventos WHERE activo_id=asset.id AND anulado_en IS NULL AND fecha>event_.fecha)
 THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
 IF nullif(trim(d->>'motivo'),'') IS NULL OR length(d->>'motivo')>2000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 UPDATE public.activo_eventos SET anulado_en=ts,notas=notas||' · reversión: '||(d->>'motivo') WHERE id=event_.id;
 IF event_.movimiento_id IS NOT NULL THEN
  PERFORM set_config('ganpro.command','finance.void',true);
  PERFORM public.ganpro_finance_void(jsonb_build_object('id',event_.movimiento_id,'fecha',ts,'motivo',d->>'motivo'));
  PERFORM set_config('ganpro.command','company.asset-reverse',true);
 END IF;
 UPDATE public.activos_empresa SET server_updated_at=public.ganpro_next_sync_ms() WHERE id=asset.id;
 RETURN jsonb_build_object('id',asset.id,'message','Último hecho patrimonial revertido con historial; pagos previos deben estar revertidos');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_asset_dispose(jsonb),public.ganpro_asset_reverse(jsonb) FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION public.ganpro_asset_cancel(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
DECLARE asset public.activos_empresa; ts bigint:=(d->>'fecha')::bigint; original_date bigint;
BEGIN
 IF public.ganpro_rol() IS DISTINCT FROM 'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_assert_open(ts);
 SELECT * INTO asset FROM public.activos_empresa WHERE id=d->>'id' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 IF asset.anulado_en IS NOT NULL THEN RAISE EXCEPTION 'GANPRO_ALREADY_REVERSED'; END IF;
 IF asset.server_updated_at IS DISTINCT FROM (d->>'expected_version')::bigint THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 IF nullif(trim(d->>'motivo'),'') IS NULL OR length(d->>'motivo')>2000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 original_date=coalesce(asset.fecha_adquisicion,(extract(epoch FROM ((asset.primer_mes||'-01')::date::timestamp AT TIME ZONE 'America/Argentina/Buenos_Aires'))*1000)::bigint);
 IF EXISTS(SELECT 1 FROM public.cierres_caja WHERE hasta>=original_date) THEN RAISE EXCEPTION 'GANPRO_CLOSED_PERIOD'; END IF;
 IF ts<coalesce(asset.fecha_adquisicion,0) OR EXISTS(SELECT 1 FROM public.activo_eventos WHERE activo_id=asset.id AND anulado_en IS NULL) THEN RAISE EXCEPTION 'GANPRO_REVERSAL_REQUIRED'; END IF;
 UPDATE public.activos_empresa SET anulado_en=ts,server_updated_at=public.ganpro_next_sync_ms() WHERE id=asset.id;
 IF asset.movimiento_id IS NOT NULL THEN
  PERFORM set_config('ganpro.command','finance.void',true);
  PERFORM public.ganpro_finance_void(jsonb_build_object('id',asset.movimiento_id,'fecha',ts,'motivo',d->>'motivo'));
  PERFORM set_config('ganpro.command','company.asset-cancel',true);
 END IF;
 RETURN jsonb_build_object('id',asset.id,'message','Incorporación anulada con historial; caja y pagos no se modifican automáticamente');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_asset_cancel(jsonb) FROM PUBLIC,anon,authenticated,service_role;

-- 20261219000091_reproductive_origins.sql / SHA256 2849edecc5a78b2409dc942f591081f56dbdc0807dfdba7497a936ff08a44d28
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

-- 20261219000092_multiple_births.sql / SHA256 6fb03e8b534a372579fc1cf41fe1b3b89be754ebf153f62a1f34aee6f01e6090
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

-- 20261219000093_business_guards.sql / SHA256 5df5f7bec62861538d3144c36cc2ac73e68305ebdc4a332bc6fd004ee6b842c6
CREATE OR REPLACE FUNCTION public.ganpro_guard_managed_document() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
DECLARE cmd text:=coalesce(current_setting('ganpro.command',true),''); BEGIN
 IF TG_OP='INSERT' THEN
  IF NEW.ledger_version=1 AND cmd NOT IN('stock.movement','finance.document','supply.purchase','finance.retention-use','finance.liquidate','finance.offset','finance.offset-reverse') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
  RETURN NEW;
 END IF;
 IF TG_OP='UPDATE' AND OLD.ledger_version=0 AND NEW.ledger_version=1 AND cmd<>'finance.adopt' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF TG_OP='UPDATE' AND OLD.es_inventario AND NEW.anulado_en IS DISTINCT FROM OLD.anulado_en THEN RAISE EXCEPTION 'GANPRO_REVERSAL_REQUIRED'; END IF;
 IF OLD.ledger_version=1 THEN
  IF TG_OP='DELETE' THEN RAISE EXCEPTION 'GANPRO_REVERSAL_REQUIRED'; END IF;
  IF cmd NOT IN('finance.settle','finance.reverse','finance.void','stock.movement','finance.document','supply.purchase','finance.retention-use','finance.liquidate','finance.offset','finance.offset-reverse') AND
   (to_jsonb(NEW)-ARRAY['server_updated_at','updated_at','dte_estado']) IS DISTINCT FROM (to_jsonb(OLD)-ARRAY['server_updated_at','updated_at','dte_estado']) THEN
   RAISE EXCEPTION 'GANPRO_CONFLICT' USING ERRCODE='40001';
  END IF;
  IF NEW.ledger_version<>OLD.ledger_version THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 END IF;
 RETURN coalesce(NEW,OLD);
END $$;
REVOKE ALL ON FUNCTION public.ganpro_guard_managed_document() FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION public.ganpro_inventory_close(d jsonb) RETURNS jsonb LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
DECLARE a public.animals; price numeric; animals jsonb:='[]'; supplies jsonb; heads int:=0; kg numeric:=0; val numeric:=0; supplies_value numeric;
 ident text; ts bigint:=public.ganpro_next_sync_ms(); wall_ms bigint:=(extract(epoch FROM clock_timestamp())*1000)::bigint; previous public.inventario_cierres; result jsonb; income numeric; expense numeric; consumption numeric; sold_kg numeric; bought_kg numeric; reversal_income numeric; reversal_expense numeric; missing_kg boolean; reversed_sale_kg numeric; reversed_purchase_kg numeric; reversal_missing boolean; BEGIN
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
  result=jsonb_build_object('desde',previous.fecha,'ingresos',income,'gastos',expense,'consumos',consumption,'variacion_animales',val-previous.valor_animales,
   'produccion_kg',CASE WHEN missing_kg OR reversal_missing THEN NULL ELSE sold_kg-bought_kg+kg-previous.kg END,'margen',income-expense-consumption+val-previous.valor_animales);
 END IF;
 INSERT INTO public.inventario_cierres(fecha,receipt_tick,cabezas,kg,valor_animales,valor_insumos,animales,insumos,resultado,actor_id)
 VALUES(wall_ms,ts,heads,kg,val,supplies_value,animals,supplies,result,auth.uid()) RETURNING id INTO ident;
 RETURN jsonb_build_object('id',ident,'message','Inventario físico y valuación conservados; comparación disponible desde el segundo corte');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_inventory_close(jsonb) FROM PUBLIC,anon,authenticated,service_role;
ALTER FUNCTION public.ganpro_finance_void(jsonb) RENAME TO ganpro_finance_void_v83;
CREATE FUNCTION public.ganpro_finance_void(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
BEGIN
 IF EXISTS(SELECT 1 FROM public.activos_empresa WHERE movimiento_id=d->>'id' AND anulado_en IS NULL)
 OR EXISTS(SELECT 1 FROM public.activo_eventos WHERE movimiento_id=d->>'id' AND anulado_en IS NULL)
 THEN RAISE EXCEPTION 'GANPRO_ASSET_CORRECTION'; END IF;
 RETURN public.ganpro_finance_void_v83(d);
END $$;
REVOKE ALL ON FUNCTION public.ganpro_finance_void_v83(jsonb),public.ganpro_finance_void(jsonb) FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION public.ganpro_protect_domain_fields() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,extensions AS $$
BEGIN
 IF TG_TABLE_NAME='animals' THEN
 IF TG_OP='UPDATE' AND (NEW.madre_id IS DISTINCT FROM OLD.madre_id OR NEW.padre_id IS DISTINCT FROM OLD.padre_id)
 AND coalesce(current_setting('ganpro.command',true),'') NOT IN('repro.stage','repro.birth','repro.parentage') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 END IF;
 IF TG_TABLE_NAME='movimientos_financieros' THEN
 IF NEW.es_capital AND (TG_OP='INSERT' OR NEW.es_capital IS DISTINCT FROM OLD.es_capital) AND coalesce(current_setting('ganpro.command',true),'')<>'finance.document' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF TG_OP='UPDATE' AND NEW.es_inventario IS DISTINCT FROM OLD.es_inventario
 AND coalesce(current_setting('ganpro.command',true),'')<>'supply.purchase' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 END IF;
 RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_protect_domain_fields() FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION public.ganpro_animals_at(ts bigint) RETURNS TABLE(id text,lote_id text,potrero_id text)
LANGUAGE sql STABLE SET search_path=pg_catalog,public,extensions AS $$
 SELECT a.id,
 CASE WHEN past.id IS NOT NULL THEN past.lote_destino_id WHEN future.id IS NOT NULL THEN future.lote_origen_id ELSE a.lote_id END,
 CASE WHEN past.id IS NOT NULL THEN past.potrero_destino_id WHEN future.id IS NOT NULL THEN future.potrero_origen_id ELSE a.potrero_id END
 FROM public.animals a
 LEFT JOIN LATERAL(SELECT * FROM public.animal_movements m WHERE m.animal_id=a.id AND fecha<=ts ORDER BY fecha DESC,created_at DESC LIMIT 1) past ON true
 LEFT JOIN LATERAL(SELECT * FROM public.animal_movements m WHERE m.animal_id=a.id AND fecha>ts ORDER BY fecha,created_at LIMIT 1) future ON true
 LEFT JOIN LATERAL(SELECT tipo,valor FROM public.eventos e WHERE e.animal_id=a.id AND timestamp<=ts AND tipo IN('COMPRA','NACIMIENTO','ALTA_INICIAL','VENTA','MUERTE','ANULACION') ORDER BY timestamp DESC,created_at DESC LIMIT 1) life ON true
 WHERE coalesce((SELECT min(timestamp) FROM public.eventos WHERE animal_id=a.id AND tipo IN('COMPRA','NACIMIENTO','ALTA_INICIAL')),a.created_at)<=ts
 AND CASE WHEN life.tipo IN('VENTA','MUERTE') THEN false WHEN life.tipo='ANULACION' THEN life.valor>0
 WHEN life.tipo IN('COMPRA','NACIMIENTO','ALTA_INICIAL') THEN true ELSE a.estado='ACTIVO' OR a.updated_at>ts END
$$;
REVOKE ALL ON FUNCTION public.ganpro_animals_at(bigint) FROM PUBLIC,anon,authenticated,service_role;
CREATE INDEX ganpro_entry_history ON public.eventos(animal_id,tipo,timestamp);
CREATE INDEX ganpro_pending_weights ON public.eventos(id) WHERE tipo IN('PESO_ORIGEN_PENDIENTE','PESAJE_INCOMPLETO');
CREATE INDEX ganpro_pending_health ON public.operation_logs(id) WHERE NOT receptores_fijados;
CREATE INDEX ganpro_legacy_finance ON public.movimientos_financieros(id) WHERE ledger_version=0;

-- 20261219000094_operations_review.sql / SHA256 0d4860e41dd3d6a75e8fca55a173e5b19dd94b635f8a5ad38a9d9b4a7c26a2bd
ALTER TABLE public.operation_logs ADD COLUMN respaldo_destinatarios text CHECK(length(respaldo_destinatarios)<=1000);
-- Only an explicit individual recipient is sufficient evidence for an automatic reconciliation.
DO $recipients$ DECLARE previous_command text:=current_setting('ganpro.command',true); BEGIN
 PERFORM set_config('ganpro.command','migration.explicit-health-recipient',true);
 INSERT INTO public.aplicacion_animales(aplicacion_id,animal_id)
 SELECT l.id,l.animal_id FROM public.operation_logs l JOIN public.animals a ON a.id=l.animal_id
 WHERE NOT l.receptores_fijados AND coalesce(l.cantidad_animales,1)=1 AND l.fecha_aplicacion<=public.ganpro_now_ms()
 AND (a.fecha_nacimiento IS NULL OR a.fecha_nacimiento<=l.fecha_aplicacion)
 AND NOT EXISTS(SELECT 1 FROM public.aplicacion_animales r WHERE r.aplicacion_id=l.id AND r.animal_id<>l.animal_id)
 ON CONFLICT(aplicacion_id,animal_id) DO NOTHING;
 UPDATE public.operation_logs l SET receptores_fijados=true,cantidad_animales=1,
 respaldo_destinatarios='Conciliación por animal_id individual explícito en el registro original; sin otra aplicación ni cambio de costo.'
 WHERE NOT l.receptores_fijados AND coalesce(l.cantidad_animales,1)=1 AND l.fecha_aplicacion<=public.ganpro_now_ms()
 AND EXISTS(SELECT 1 FROM public.animals a WHERE a.id=l.animal_id AND (a.fecha_nacimiento IS NULL OR a.fecha_nacimiento<=l.fecha_aplicacion))
 AND EXISTS(SELECT 1 FROM public.aplicacion_animales r WHERE r.aplicacion_id=l.id AND r.animal_id=l.animal_id)
 AND NOT EXISTS(SELECT 1 FROM public.aplicacion_animales r WHERE r.aplicacion_id=l.id AND r.animal_id<>l.animal_id);
 PERFORM set_config('ganpro.command',coalesce(previous_command,''),true);
END $recipients$;
CREATE TABLE public.revisiones_operativas(
 id text PRIMARY KEY DEFAULT gen_random_uuid()::text,tipo text NOT NULL CHECK(tipo IN('PESO','ALTA','SANIDAD','FINANZAS')),
 registro_id text NOT NULL,responsable_id uuid NOT NULL REFERENCES public.perfiles(id),
 estado text NOT NULL CHECK(estado IN('ABIERTA','EN_REVISION','CONCILIADA')),notas text NOT NULL,
 version bigint NOT NULL DEFAULT public.ganpro_next_sync_ms(),UNIQUE(tipo,registro_id)
);
ALTER TABLE public.revisiones_operativas ENABLE ROW LEVEL SECURITY;
CREATE POLICY review_admin ON public.revisiones_operativas FOR SELECT TO authenticated USING(public.ganpro_rol()='admin');
GRANT SELECT ON public.revisiones_operativas TO authenticated;
CREATE TRIGGER ganpro_audit AFTER INSERT OR UPDATE ON public.revisiones_operativas FOR EACH ROW EXECUTE FUNCTION public.ganpro_audit_row();
CREATE FUNCTION public.ganpro_pending_records() RETURNS TABLE(tipo text,id text,animal_id text,identificacion text,fecha bigint,detalle text,expected_version bigint)
LANGUAGE sql STABLE SET search_path=pg_catalog,public,extensions AS $$
 SELECT 'PESO',e.id,e.animal_id,a.id_caravana,e.timestamp,e.tipo||' · '||coalesce(e.valor::text,'sin valor'),e.server_updated_at
 FROM public.eventos e JOIN public.animals a ON a.id=e.animal_id WHERE e.tipo IN('PESO_ORIGEN_PENDIENTE','PESAJE_INCOMPLETO')
 UNION ALL SELECT 'ALTA',a.id,a.id,a.id_caravana,a.created_at,'Sin origen inicial reconocido',a.server_updated_at
 FROM public.animals a WHERE NOT EXISTS(SELECT 1 FROM public.eventos e WHERE e.animal_id=a.id AND e.tipo IN('COMPRA','NACIMIENTO','ALTA_INICIAL'))
 UNION ALL SELECT 'SANIDAD',l.id,l.animal_id,a.id_caravana,l.fecha_aplicacion,'Destinatarios históricos sin fijar',l.server_updated_at
 FROM public.operation_logs l LEFT JOIN public.animals a ON a.id=l.animal_id WHERE NOT l.receptores_fijados
 UNION ALL SELECT 'FINANZAS',m.id,NULL,m.contraparte,m.fecha,coalesce(m.descripcion,m.tipo),m.server_updated_at
 FROM public.movimientos_financieros m WHERE m.ledger_version=0
$$;
CREATE FUNCTION public.ganpro_review_save(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
DECLARE old_ public.revisiones_operativas; ident text;
BEGIN
 IF public.ganpro_rol() IS DISTINCT FROM 'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF d->>'estado' IS NULL OR d->>'estado' NOT IN('ABIERTA','EN_REVISION','CONCILIADA')
 OR nullif(trim(d->>'notas'),'') IS NULL OR length(d->>'notas')>3000
 OR NOT EXISTS(SELECT 1 FROM public.perfiles WHERE id=(d->>'responsable_id')::uuid AND aprobado AND rol IN('admin','campo'))
 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 SELECT * INTO old_ FROM public.revisiones_operativas WHERE tipo=d->>'tipo' AND registro_id=d->>'registro_id' FOR UPDATE;
 IF FOUND AND old_.version IS DISTINCT FROM (d->>'expected_version')::bigint THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 IF NOT FOUND AND NOT EXISTS(SELECT 1 FROM public.ganpro_pending_records() p WHERE p.tipo=d->>'tipo' AND p.id=d->>'registro_id') THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 IF d->>'estado'='CONCILIADA' AND EXISTS(SELECT 1 FROM public.ganpro_pending_records() p WHERE p.tipo=d->>'tipo' AND p.id=d->>'registro_id')
 THEN RAISE EXCEPTION 'GANPRO_PENDING_RECONCILIATION'; END IF;
 INSERT INTO public.revisiones_operativas(tipo,registro_id,responsable_id,estado,notas)
 VALUES(d->>'tipo',d->>'registro_id',(d->>'responsable_id')::uuid,d->>'estado',d->>'notas')
 ON CONFLICT(tipo,registro_id) DO UPDATE SET responsable_id=EXCLUDED.responsable_id,estado=EXCLUDED.estado,notas=EXCLUDED.notas,version=public.ganpro_next_sync_ms()
 RETURNING id INTO ident;
 RETURN jsonb_build_object('id',ident,'message','Responsable y seguimiento registrados; datos originales conservados');
END $$;
ALTER TABLE public.dispositivos_campo ADD COLUMN ultimo_intercambio bigint,ADD COLUMN ultima_accion text;
ALTER FUNCTION public.ganpro_device_exchange(text,text,bigint,jsonb) RENAME TO ganpro_device_exchange_v83;
CREATE FUNCTION public.ganpro_device_exchange(p_hash text,p_action text,p_since bigint DEFAULT 0,p_changes jsonb DEFAULT '{}') RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,extensions AS $$
DECLARE result jsonb;
BEGIN
 result=public.ganpro_device_exchange_v83(p_hash,p_action,p_since,p_changes);
 UPDATE public.dispositivos_campo SET ultimo_intercambio=public.ganpro_now_ms(),ultima_accion=p_action WHERE token_hash=p_hash;
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_pending_records(),public.ganpro_review_save(jsonb),
 public.ganpro_device_exchange_v83(text,text,bigint,jsonb),public.ganpro_device_exchange(text,text,bigint,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.ganpro_device_exchange(text,text,bigint,jsonb) TO service_role;
CREATE OR REPLACE FUNCTION public.ganpro_management_sections(p_keys text[]) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,public,extensions AS $$
DECLARE result jsonb:='{}'; t text; key_ text; rows_ jsonb; BEGIN
 IF public.ganpro_rol() IS NULL THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF p_keys IS NULL OR NOT p_keys<@ARRAY['insumos','partidas','consumos','ciclos','pastoreo','cierres','bancos','extractos','documentos'] THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 FOR t,key_ IN SELECT * FROM (VALUES('insumos_campo','insumos'),('insumo_partidas','partidas'),('insumo_movimientos','consumos'),
 ('repro_ciclos','ciclos'),('planes_pastoreo','pastoreo'),('inventario_cierres','cierres'),('banco_lineas','bancos'),
 ('banco_extractos','extractos'),('documentos_comprobantes','documentos')) v WHERE column2=ANY(p_keys) LOOP
  IF t='repro_ciclos' THEN
   SELECT coalesce(jsonb_agg(to_jsonb(c)||jsonb_build_object('crias',(SELECT coalesce(jsonb_agg(to_jsonb(child)),'[]') FROM public.repro_crias child WHERE child.ciclo_id=c.id))),'[]') INTO rows_ FROM public.repro_ciclos c;
  ELSE
  EXECUTE format('SELECT coalesce(jsonb_agg(to_jsonb(x)-''path''-''sha256''),''[]'') FROM public.%I x',t) INTO rows_;
  END IF;
  result=result||jsonb_build_object(key_,rows_);
 END LOOP;
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_management_sections(text[]) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.ganpro_management_sections(text[]) TO authenticated;
NOTIFY pgrst, 'reload schema';
CREATE FUNCTION public.ganpro_opening_review(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
DECLARE animal public.animals; ts bigint:=(d->>'fecha')::bigint;
BEGIN
 IF public.ganpro_rol() IS DISTINCT FROM 'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_assert_open(ts);
 SELECT * INTO animal FROM public.animals WHERE id=d->>'id' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 IF animal.server_updated_at IS DISTINCT FROM (d->>'expected_version')::bigint THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 IF nullif(trim(d->>'motivo'),'') IS NULL OR length(d->>'motivo')>1000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF EXISTS(SELECT 1 FROM public.eventos WHERE animal_id=animal.id AND tipo IN('COMPRA','NACIMIENTO','ALTA_INICIAL')) THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 IF animal.fecha_nacimiento>ts OR EXISTS(SELECT 1 FROM public.eventos WHERE animal_id=animal.id AND timestamp<ts AND tipo NOT IN('GENEALOGIA','IDENTIFICACION')) THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
 INSERT INTO public.eventos(animal_id,tipo,timestamp,notas) VALUES(animal.id,'ALTA_INICIAL',ts,'Existencia inicial respaldada: '||(d->>'motivo'));
 RETURN jsonb_build_object('id',animal.id,'message','Existencia inicial respaldada; sin compra, nacimiento ni caja inventados');
END $$;
CREATE FUNCTION public.ganpro_weight_discard(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
DECLARE weight public.eventos;
BEGIN
 IF public.ganpro_rol() IS DISTINCT FROM 'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 SELECT * INTO weight FROM public.eventos WHERE id=d->>'id' AND tipo='PESAJE_INCOMPLETO' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 IF weight.server_updated_at IS DISTINCT FROM (d->>'expected_version')::bigint THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 IF nullif(trim(d->>'motivo'),'') IS NULL OR length(d->>'motivo')>1000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 UPDATE public.eventos SET tipo='PESAJE_DESCARTADO',notas=concat_ws(' · ',notas,'Registro inválido descartado del análisis: '||(d->>'motivo')) WHERE id=weight.id;
 RETURN jsonb_build_object('id',weight.animal_id,'message','Registro excluido con respaldo, conservando valor y fecha originales');
END $$;
CREATE FUNCTION public.ganpro_health_recipients_review(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
DECLARE log public.operation_logs; ids text[];
BEGIN
 IF public.ganpro_rol() IS DISTINCT FROM 'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 SELECT * INTO log FROM public.operation_logs WHERE id=d->>'id' AND NOT receptores_fijados FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 IF log.server_updated_at IS DISTINCT FROM (d->>'expected_version')::bigint THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 PERFORM public.ganpro_assert_open(log.fecha_aplicacion);
 IF jsonb_typeof(d->'animal_ids') IS DISTINCT FROM 'array' OR nullif(trim(d->>'motivo'),'') IS NULL OR length(d->>'motivo')>1000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 SELECT array_agg(value) INTO ids FROM jsonb_array_elements_text(d->'animal_ids');
 IF coalesce(cardinality(ids),0) NOT BETWEEN 1 AND 2000 OR EXISTS(SELECT 1 FROM unnest(ids) i GROUP BY i HAVING count(*)>1) THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF (log.animal_id IS NOT NULL AND (cardinality(ids)<>1 OR ids[1]<>log.animal_id)) OR EXISTS(SELECT 1 FROM unnest(ids) i WHERE NOT EXISTS(
 SELECT 1 FROM public.ganpro_animals_at(log.fecha_aplicacion) a WHERE a.id=i AND (log.lote_id IS NULL OR a.lote_id=log.lote_id))) THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 INSERT INTO public.aplicacion_animales(aplicacion_id,animal_id) SELECT log.id,i FROM unnest(ids) i ON CONFLICT(aplicacion_id,animal_id) DO NOTHING;
 IF EXISTS(SELECT 1 FROM public.aplicacion_animales WHERE aplicacion_id=log.id AND NOT animal_id=ANY(ids)) THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 UPDATE public.operation_logs SET receptores_fijados=true,cantidad_animales=cardinality(ids),
 respaldo_destinatarios=d->>'motivo' WHERE id=log.id;
 RETURN jsonb_build_object('id',log.id,'message','Destinatarios históricos fijados; fecha, retiro, insumos y costo originales conservados');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_opening_review(jsonb),public.ganpro_weight_discard(jsonb),public.ganpro_health_recipients_review(jsonb) FROM PUBLIC,anon,authenticated,service_role;

-- 20261219000095_completion_dispatcher.sql / SHA256 2d4cab102696bc75ce52bf39100e616d0b92d6634f4315ceba5481f1ae70e113
CREATE OR REPLACE FUNCTION public.ganpro_command(p_name text,p_key uuid,p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,extensions AS $$
DECLARE cached public.command_receipts; result jsonb; fingerprint text; BEGIN
 IF public.ganpro_rol()<>'admin' AND p_data->>'pagado' IS NOT NULL
 AND coalesce((p_data->>'pagado')::numeric,0)<>0 THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_lock();
 IF auth.uid() IS NULL OR coalesce(public.ganpro_rol(),'') NOT IN('admin','campo') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF (p_name LIKE 'bank.%' OR p_name LIKE 'company.%' OR p_name IN('inventory.close','config.categories','company.funding','company.reverse','company.asset-open','stock.opening-review','stock.weight-discard','health.recipients-review','operations.review','budget.save','finance.retention-use','finance.liquidate','finance.offset','finance.offset-reverse','stock.weight-review','finance.account','finance.settle','finance.transfer','finance.reverse','finance.void','finance.close','finance.adopt')) AND public.ganpro_rol()<>'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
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
 RETURN jsonb_build_object('version',95,'liquidations',true,'device_commands',true,'measurements',true,'company',true,'analysis',true);
END $$;
GRANT EXECUTE ON FUNCTION public.ganpro_v1_capabilities() TO authenticated;
CREATE FUNCTION public.ganpro_operations_status(p_kind text DEFAULT 'PESO',p_after text DEFAULT '',p_limit int DEFAULT 50) RETURNS jsonb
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
 RETURN jsonb_build_object('version',95,'fecha',public.ganpro_now_ms(),'tipo',p_kind,'filas',rows_,'totales',totals,'recibos',receipts,'dispositivos',devices,'revisiones',reviews);
END $$;
REVOKE ALL ON FUNCTION public.ganpro_operations_status(text,text,int) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.ganpro_operations_status(text,text,int) TO authenticated;
NOTIFY pgrst, 'reload schema';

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

-- Refrescar el catálogo de PostgREST una vez confirmada la transacción.
NOTIFY pgrst, 'reload schema';
COMMIT;
-- Los tres deben devolver true después de una ejecución completa.
SELECT
 to_regprocedure('public.ganpro_ledger_snapshot(text)') IS NOT NULL AS finanzas_instaladas,
 to_regprocedure('public.ganpro_management_snapshot()') IS NOT NULL AS gestion_instalada,
 to_regprocedure('public.ganpro_stock_capabilities()') IS NOT NULL AS ultima_migracion_instalada;
