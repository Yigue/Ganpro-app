BEGIN;
CREATE TABLE public.investigaciones(
 id text PRIMARY KEY DEFAULT gen_random_uuid()::text,parent_id text REFERENCES public.investigaciones(id),
 titulo text NOT NULL,pregunta text NOT NULL,metodo text NOT NULL,conclusion text,
 filtros jsonb NOT NULL,supuestos jsonb NOT NULL,fuentes jsonb NOT NULL,snapshot jsonb NOT NULL,
 actor_id uuid NOT NULL REFERENCES public.perfiles(id),fecha bigint NOT NULL DEFAULT public.ganpro_now_ms()
);
ALTER TABLE public.investigaciones ENABLE ROW LEVEL SECURITY;
CREATE POLICY analysis_read ON public.investigaciones FOR SELECT TO authenticated USING(public.ganpro_rol() IS NOT NULL);
CREATE FUNCTION public.ganpro_analysis_save(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=public AS $$
DECLARE from_ts bigint:=(d->>'desde')::bigint; to_ts bigint:=(d->>'hasta')::bigint; ident text;
 snap jsonb; sources jsonb:=coalesce(d->'fuentes','[]'); BEGIN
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
 'documentos',(SELECT coalesce(jsonb_agg(jsonb_build_object('id',id,'tipo',tipo,'categoria',categoria,'monto',monto,'fecha',fecha)),'[]')
 FROM public.movimientos_financieros WHERE fecha BETWEEN from_ts AND to_ts AND anulado_en IS NULL AND NOT es_inventario AND (d->>'lote_id' IS NULL OR lote_id=d->>'lote_id')),
 'precios',(SELECT coalesce(jsonb_agg(to_jsonb(p)),'[]') FROM (SELECT * FROM public.precios_mercado WHERE fecha<=public.ganpro_now_ms() ORDER BY fecha DESC LIMIT 1) p))
 INTO snap;
 INSERT INTO public.investigaciones(parent_id,titulo,pregunta,metodo,conclusion,filtros,supuestos,fuentes,snapshot,actor_id)
 VALUES(d->>'parent_id',d->>'titulo',d->>'pregunta',d->>'metodo',d->>'conclusion',
 jsonb_build_object('desde',from_ts,'hasta',to_ts,'lote_id',d->>'lote_id'),coalesce(d->'supuestos','{}'),sources,snap,auth.uid())
 RETURNING id INTO ident;
 RETURN jsonb_build_object('id',ident,'message','Análisis y datos de origen conservados');
END $$;
CREATE TRIGGER ganpro_audit AFTER INSERT ON public.investigaciones FOR EACH ROW EXECUTE FUNCTION public.ganpro_audit_row();
REVOKE ALL ON FUNCTION public.ganpro_analysis_save(jsonb) FROM PUBLIC;
COMMIT;
