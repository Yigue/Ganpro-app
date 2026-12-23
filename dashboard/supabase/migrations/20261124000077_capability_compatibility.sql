BEGIN;
CREATE OR REPLACE FUNCTION public.ganpro_stock_capabilities() RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE dispatcher text; stock_ text; BEGIN
 IF auth.uid() IS NULL OR coalesce(public.ganpro_rol(),'') NOT IN('admin','campo','asesor') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 SELECT pg_get_functiondef('public.ganpro_command(text,uuid,jsonb)'::regprocedure) INTO dispatcher;
 SELECT pg_get_functiondef('public.ganpro_stock_movement(jsonb)'::regprocedure) INTO stock_;
 RETURN jsonb_build_object('version',60,'intake',position('WHEN ''stock.generic''' IN dispatcher)>0 AND to_regprocedure('public.ganpro_stock_generic(jsonb)') IS NOT NULL,'movement',position('jsonb_array_elements_text(d->''animal_ids'')' IN stock_)>0 AND position('desbaste_pct' IN stock_)>0 AND to_regprocedure('public.ganpro_finance_settle_v56(jsonb)') IS NOT NULL AND position('kg_facturados' IN pg_get_functiondef('public.ganpro_finance_document_v66(jsonb)'::regprocedure))>0,'lots',position('WHEN ''stock.lot-save''' IN dispatcher)>0 AND to_regprocedure('public.ganpro_lot_save(jsonb)') IS NOT NULL);
END $$;

NOTIFY pgrst, 'reload schema';
COMMIT;
