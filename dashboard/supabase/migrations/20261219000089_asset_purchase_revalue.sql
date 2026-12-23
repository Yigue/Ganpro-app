BEGIN;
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
COMMIT;
