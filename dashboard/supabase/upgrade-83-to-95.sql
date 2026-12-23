-- GANPRO: base 01–83 completas. Ejecutar TODO junto; respaldo y ensayo previos.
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

NOTIFY pgrst, 'reload schema';
COMMIT;
