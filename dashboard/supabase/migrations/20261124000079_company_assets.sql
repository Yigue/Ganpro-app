BEGIN;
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
COMMIT;
