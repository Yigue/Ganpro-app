BEGIN;
ALTER TABLE public.eventos ADD COLUMN origen_peso text NOT NULL DEFAULT 'LEGADO'
 CHECK(origen_peso IN('LEGADO','INDIVIDUAL','COLECTIVO','ESTIMADO'));
-- Invalid legacy readings retain their value, date and identity for review.
UPDATE public.eventos SET tipo='PESAJE_INCOMPLETO'
 WHERE tipo='PESAJE' AND (valor IS NULL OR valor<=0 OR valor>9999 OR valor='NaN'::float8);
-- The original amount and timestamp remain available. Purchase averages are estimates.
UPDATE public.eventos e SET tipo='PESO_ESTIMADO',origen_peso='COLECTIVO'
WHERE e.tipo='PESAJE' AND EXISTS(
 SELECT 1 FROM public.eventos entry WHERE entry.animal_id=e.animal_id
 AND entry.tipo='COMPRA' AND entry.timestamp=e.timestamp)
AND EXISTS(SELECT 1 FROM public.movimientos_financieros d WHERE e.animal_id=ANY(d.animal_ids)
 AND d.categoria='COMPRA' AND d.fecha=e.timestamp AND d.kg IS NOT NULL AND d.cabezas>0
 AND abs(e.valor-d.kg/d.cabezas)<0.0001);
-- A weight is a measurement only when the recorded operation provides that provenance.
UPDATE public.eventos e SET tipo='PESO_ESTIMADO',origen_peso='ESTIMADO'
 WHERE e.tipo='PESAJE' AND EXISTS(SELECT 1 FROM public.command_audit a
 WHERE a.table_name='eventos' AND a.record_id=e.id AND a.source='stock.generic');
UPDATE public.eventos e SET origen_peso='INDIVIDUAL'
 WHERE e.tipo='PESAJE' AND EXISTS(SELECT 1 FROM public.command_audit a
 WHERE a.table_name='eventos' AND a.record_id=e.id AND a.source IN('stock.save','stock.readings','stock.import','sync'));
UPDATE public.eventos SET tipo='PESO_ORIGEN_PENDIENTE' WHERE tipo='PESAJE' AND origen_peso='LEGADO';
CREATE FUNCTION public.ganpro_weight_origin() RETURNS trigger
LANGUAGE plpgsql SET search_path=public AS $$
BEGIN
 IF NEW.tipo='PESAJE' THEN
  IF NEW.valor IS NULL OR NEW.valor<=0 OR NEW.valor>9999 OR NEW.valor='NaN'::float8 THEN
   RAISE EXCEPTION 'GANPRO_INVALID_INPUT';
  END IF;
  IF current_setting('ganpro.command',true) IN('stock.movement','stock.generic') THEN
   NEW.tipo='PESO_ESTIMADO';NEW.origen_peso=CASE WHEN current_setting('ganpro.command',true)='stock.generic' THEN 'ESTIMADO' ELSE 'COLECTIVO' END;
  ELSE NEW.origen_peso='INDIVIDUAL'; END IF;
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER weight_origin BEFORE INSERT ON public.eventos
 FOR EACH ROW EXECUTE FUNCTION public.ganpro_weight_origin();

ALTER TABLE public.potrero_feeding_logs ADD COLUMN kg_materia_seca numeric(18,4);
CREATE FUNCTION public.ganpro_feeding_dry_matter() RETURNS trigger
LANGUAGE plpgsql SET search_path=public AS $$
DECLARE fraction numeric; BEGIN
 IF current_setting('ganpro.command',true)='nutrition.deliver' THEN
  SELECT sum((x->>'porcentaje')::numeric*s.materia_seca_pct/10000)
  INTO fraction FROM jsonb_array_elements(NEW.snapshot_formula) x
  JOIN public.suplementos s ON s.id=x->>'suplemento_id';
  IF fraction IS NULL OR fraction<=0 OR fraction>1 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
  NEW.kg_materia_seca=round(NEW.cantidad_kg::numeric*fraction,4);
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER feeding_dry_matter BEFORE INSERT ON public.potrero_feeding_logs
 FOR EACH ROW EXECUTE FUNCTION public.ganpro_feeding_dry_matter();
REVOKE ALL ON FUNCTION public.ganpro_weight_origin(),public.ganpro_feeding_dry_matter() FROM PUBLIC;
COMMIT;
