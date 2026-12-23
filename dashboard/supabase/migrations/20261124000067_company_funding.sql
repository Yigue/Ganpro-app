BEGIN;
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
COMMIT;
