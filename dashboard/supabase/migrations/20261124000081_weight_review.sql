BEGIN;
CREATE FUNCTION public.ganpro_weight_review(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=public AS $$
DECLARE weight public.eventos; origin text:=d->>'origen'; BEGIN
 IF public.ganpro_rol()<>'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF origin NOT IN('INDIVIDUAL','COLECTIVO','ESTIMADO') OR nullif(trim(d->>'motivo'),'') IS NULL OR length(d->>'motivo')>1000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 SELECT * INTO weight FROM public.eventos WHERE id=d->>'id' AND tipo IN('PESO_ORIGEN_PENDIENTE','PESO_ESTIMADO','PESAJE');
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 IF weight.server_updated_at IS DISTINCT FROM (d->>'expected_version')::bigint THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 IF weight.valor IS NULL OR weight.valor<=0 OR weight.valor>9999 OR weight.valor='NaN'::float8 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 UPDATE public.eventos SET tipo=CASE WHEN origin='INDIVIDUAL' THEN 'PESAJE' ELSE 'PESO_ESTIMADO' END,
 origen_peso=origin,notas=concat_ws(' · ',notas,'Procedencia revisada: '||(d->>'motivo')) WHERE id=weight.id;
 RETURN jsonb_build_object('id',weight.animal_id,'message','Procedencia del peso revisada con fecha y valor originales');
END $$;
CREATE FUNCTION public.ganpro_guard_weight_update() RETURNS trigger
LANGUAGE plpgsql SET search_path=public AS $$
BEGIN
 IF OLD.tipo IN('PESAJE','PESO_ESTIMADO','PESO_ORIGEN_PENDIENTE') AND
 (NEW.origen_peso IS DISTINCT FROM OLD.origen_peso OR NEW.tipo IS DISTINCT FROM OLD.tipo)
 AND current_setting('ganpro.command',true) IS DISTINCT FROM 'stock.weight-review' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF NEW.tipo='PESAJE' AND (NEW.valor IS NULL OR NEW.valor<=0 OR NEW.valor>9999 OR NEW.valor='NaN'::float8) THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER guard_weight_update BEFORE UPDATE ON public.eventos FOR EACH ROW EXECUTE FUNCTION public.ganpro_guard_weight_update();
REVOKE ALL ON FUNCTION public.ganpro_weight_review(jsonb),public.ganpro_guard_weight_update() FROM PUBLIC;
COMMIT;
