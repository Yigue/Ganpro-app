BEGIN;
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
COMMIT;
