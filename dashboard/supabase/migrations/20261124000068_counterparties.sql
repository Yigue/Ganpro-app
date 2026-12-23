BEGIN;
CREATE TABLE public.terceros(
 id text PRIMARY KEY DEFAULT gen_random_uuid()::text,nombre text NOT NULL CHECK(length(trim(nombre)) BETWEEN 1 AND 200),
 documento text,contacto text,notas text,server_updated_at bigint NOT NULL DEFAULT public.ganpro_next_sync_ms()
);
CREATE UNIQUE INDEX terceros_name ON public.terceros(lower(trim(nombre)));
ALTER TABLE public.terceros ENABLE ROW LEVEL SECURITY;
CREATE POLICY thirdparty_read ON public.terceros FOR SELECT TO authenticated USING(public.ganpro_rol() IS NOT NULL);
ALTER TABLE public.movimientos_financieros ADD COLUMN tercero_id text REFERENCES public.terceros(id);
CREATE FUNCTION public.ganpro_counterparty_save(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=public AS $$
DECLARE ident text:=coalesce(d->>'id',gen_random_uuid()::text); old public.terceros; BEGIN
 IF length(d->>'nombre')>200 OR length(d->>'contacto')>300 OR length(d->>'notas')>2000
 OR nullif(trim(d->>'nombre'),'') IS NULL THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF EXISTS(SELECT 1 FROM public.terceros WHERE lower(trim(nombre))=lower(trim(d->>'nombre')) AND id<>ident) THEN RAISE EXCEPTION 'GANPRO_DUPLICATE_PARTY'; END IF;
 SELECT * INTO old FROM public.terceros WHERE id=ident;
 IF NOT FOUND AND d ? 'id' THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 IF FOUND AND old.server_updated_at IS DISTINCT FROM (d->>'expected_version')::bigint THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 INSERT INTO public.terceros(id,nombre,documento,contacto,notas) VALUES(ident,trim(d->>'nombre'),d->>'documento',d->>'contacto',d->>'notas')
 ON CONFLICT(id) DO UPDATE SET nombre=EXCLUDED.nombre,documento=EXCLUDED.documento,contacto=EXCLUDED.contacto,notas=EXCLUDED.notas,server_updated_at=public.ganpro_next_sync_ms();
 RETURN jsonb_build_object('id',ident,'message','Cliente / proveedor guardado');
END $$;
ALTER FUNCTION public.ganpro_finance_document(jsonb) RENAME TO ganpro_finance_document_v66;
CREATE FUNCTION public.ganpro_finance_document(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=public AS $$
DECLARE party public.terceros; result jsonb; BEGIN
 IF nullif(d->>'tercero_id','') IS NOT NULL THEN
  SELECT * INTO party FROM public.terceros WHERE id=d->>'tercero_id';
  IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
  d=d||jsonb_build_object('contraparte',party.nombre);
 END IF;
 result=public.ganpro_finance_document_v66(d);
 IF party.id IS NOT NULL THEN UPDATE public.movimientos_financieros SET tercero_id=party.id WHERE id=result->>'id'; END IF;
 RETURN result;
END $$;
CREATE TRIGGER ganpro_audit AFTER INSERT OR UPDATE OR DELETE ON public.terceros FOR EACH ROW EXECUTE FUNCTION public.ganpro_audit_row();
REVOKE ALL ON FUNCTION public.ganpro_counterparty_save(jsonb),public.ganpro_finance_document_v66(jsonb),public.ganpro_finance_document(jsonb) FROM PUBLIC;
COMMIT;
