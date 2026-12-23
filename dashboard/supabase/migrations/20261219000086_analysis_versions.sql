BEGIN;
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
COMMIT;
