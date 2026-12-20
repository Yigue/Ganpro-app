BEGIN;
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
COMMIT;
