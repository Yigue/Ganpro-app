BEGIN;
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

COMMIT;
