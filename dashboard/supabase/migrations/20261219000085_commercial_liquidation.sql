BEGIN;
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
COMMIT;
