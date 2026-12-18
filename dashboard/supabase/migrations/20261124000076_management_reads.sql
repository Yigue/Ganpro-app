BEGIN;
CREATE FUNCTION public.ganpro_management_sections(p_keys text[]) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=public AS $$
DECLARE result jsonb:='{}'; t text; key_ text; rows_ jsonb; BEGIN
 IF public.ganpro_rol() IS NULL THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF p_keys IS NULL OR NOT p_keys<@ARRAY['insumos','partidas','consumos','ciclos','pastoreo','cierres','bancos','extractos','documentos'] THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 FOR t,key_ IN SELECT * FROM (VALUES('insumos_campo','insumos'),('insumo_partidas','partidas'),('insumo_movimientos','consumos'),
 ('repro_ciclos','ciclos'),('planes_pastoreo','pastoreo'),('inventario_cierres','cierres'),('banco_lineas','bancos'),
 ('banco_extractos','extractos'),('documentos_comprobantes','documentos')) v WHERE column2=ANY(p_keys) LOOP
  EXECUTE format('SELECT coalesce(jsonb_agg(to_jsonb(x)-''path''-''sha256''),''[]'') FROM public.%I x',t) INTO rows_;
  result=result||jsonb_build_object(key_,rows_);
 END LOOP;
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_management_sections(text[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ganpro_management_sections(text[]) TO authenticated;
NOTIFY pgrst, 'reload schema';
COMMIT;
