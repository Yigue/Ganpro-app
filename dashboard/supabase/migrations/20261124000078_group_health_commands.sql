BEGIN;
CREATE FUNCTION public.ganpro_health_apply_many(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=public AS $$
DECLARE ident text; ids text[]; receipt jsonb; receipts jsonb:='[]'; BEGIN
 IF jsonb_typeof(d->'animal_ids')<>'array' THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 SELECT array_agg(value) INTO ids FROM jsonb_array_elements_text(d->'animal_ids');
 IF coalesce(cardinality(ids),0) NOT BETWEEN 1 AND 1000 OR
 EXISTS(SELECT 1 FROM unnest(ids) value GROUP BY value HAVING count(*)>1) THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 FOREACH ident IN ARRAY ids LOOP
  receipt=public.ganpro_health_apply((d-'animal_ids')||jsonb_build_object('animal_id',ident));
  receipts=receipts||jsonb_build_array(receipt);
 END LOOP;
 RETURN jsonb_build_object('message','Aplicación y destinatarios registrados','aplicaciones',receipts,'cantidad',cardinality(ids));
END $$;
REVOKE ALL ON FUNCTION public.ganpro_health_apply_many(jsonb) FROM PUBLIC;
NOTIFY pgrst, 'reload schema';
COMMIT;
