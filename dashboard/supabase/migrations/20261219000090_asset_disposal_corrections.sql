BEGIN;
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
COMMIT;
