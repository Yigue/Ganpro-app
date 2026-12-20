BEGIN;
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
COMMIT;
