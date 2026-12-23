BEGIN;
ALTER TABLE public.operation_logs ADD COLUMN respaldo_destinatarios text CHECK(length(respaldo_destinatarios)<=1000);
-- Only an explicit individual recipient is sufficient evidence for an automatic reconciliation.
DO $recipients$ DECLARE previous_command text:=current_setting('ganpro.command',true); BEGIN
 PERFORM set_config('ganpro.command','migration.explicit-health-recipient',true);
 INSERT INTO public.aplicacion_animales(aplicacion_id,animal_id)
 SELECT l.id,l.animal_id FROM public.operation_logs l JOIN public.animals a ON a.id=l.animal_id
 WHERE NOT l.receptores_fijados AND coalesce(l.cantidad_animales,1)=1 AND l.fecha_aplicacion<=public.ganpro_now_ms()
 AND (a.fecha_nacimiento IS NULL OR a.fecha_nacimiento<=l.fecha_aplicacion)
 AND NOT EXISTS(SELECT 1 FROM public.aplicacion_animales r WHERE r.aplicacion_id=l.id AND r.animal_id<>l.animal_id)
 ON CONFLICT(aplicacion_id,animal_id) DO NOTHING;
 UPDATE public.operation_logs l SET receptores_fijados=true,cantidad_animales=1,
 respaldo_destinatarios='Conciliación por animal_id individual explícito en el registro original; sin otra aplicación ni cambio de costo.'
 WHERE NOT l.receptores_fijados AND coalesce(l.cantidad_animales,1)=1 AND l.fecha_aplicacion<=public.ganpro_now_ms()
 AND EXISTS(SELECT 1 FROM public.animals a WHERE a.id=l.animal_id AND (a.fecha_nacimiento IS NULL OR a.fecha_nacimiento<=l.fecha_aplicacion))
 AND EXISTS(SELECT 1 FROM public.aplicacion_animales r WHERE r.aplicacion_id=l.id AND r.animal_id=l.animal_id)
 AND NOT EXISTS(SELECT 1 FROM public.aplicacion_animales r WHERE r.aplicacion_id=l.id AND r.animal_id<>l.animal_id);
 PERFORM set_config('ganpro.command',coalesce(previous_command,''),true);
END $recipients$;
CREATE TABLE public.revisiones_operativas(
 id text PRIMARY KEY DEFAULT gen_random_uuid()::text,tipo text NOT NULL CHECK(tipo IN('PESO','ALTA','SANIDAD','FINANZAS')),
 registro_id text NOT NULL,responsable_id uuid NOT NULL REFERENCES public.perfiles(id),
 estado text NOT NULL CHECK(estado IN('ABIERTA','EN_REVISION','CONCILIADA')),notas text NOT NULL,
 version bigint NOT NULL DEFAULT public.ganpro_next_sync_ms(),UNIQUE(tipo,registro_id)
);
ALTER TABLE public.revisiones_operativas ENABLE ROW LEVEL SECURITY;
CREATE POLICY review_admin ON public.revisiones_operativas FOR SELECT TO authenticated USING(public.ganpro_rol()='admin');
GRANT SELECT ON public.revisiones_operativas TO authenticated;
CREATE TRIGGER ganpro_audit AFTER INSERT OR UPDATE ON public.revisiones_operativas FOR EACH ROW EXECUTE FUNCTION public.ganpro_audit_row();
CREATE FUNCTION public.ganpro_pending_records() RETURNS TABLE(tipo text,id text,animal_id text,identificacion text,fecha bigint,detalle text,expected_version bigint)
LANGUAGE sql STABLE SET search_path=pg_catalog,public,extensions AS $$
 SELECT 'PESO',e.id,e.animal_id,a.id_caravana,e.timestamp,e.tipo||' · '||coalesce(e.valor::text,'sin valor'),e.server_updated_at
 FROM public.eventos e JOIN public.animals a ON a.id=e.animal_id WHERE e.tipo IN('PESO_ORIGEN_PENDIENTE','PESAJE_INCOMPLETO')
 UNION ALL SELECT 'ALTA',a.id,a.id,a.id_caravana,a.created_at,'Sin origen inicial reconocido',a.server_updated_at
 FROM public.animals a WHERE NOT EXISTS(SELECT 1 FROM public.eventos e WHERE e.animal_id=a.id AND e.tipo IN('COMPRA','NACIMIENTO','ALTA_INICIAL'))
 UNION ALL SELECT 'SANIDAD',l.id,l.animal_id,a.id_caravana,l.fecha_aplicacion,'Destinatarios históricos sin fijar',l.server_updated_at
 FROM public.operation_logs l LEFT JOIN public.animals a ON a.id=l.animal_id WHERE NOT l.receptores_fijados
 UNION ALL SELECT 'FINANZAS',m.id,NULL,m.contraparte,m.fecha,coalesce(m.descripcion,m.tipo),m.server_updated_at
 FROM public.movimientos_financieros m WHERE m.ledger_version=0
$$;
CREATE FUNCTION public.ganpro_review_save(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
DECLARE old_ public.revisiones_operativas; ident text;
BEGIN
 IF public.ganpro_rol() IS DISTINCT FROM 'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF d->>'estado' IS NULL OR d->>'estado' NOT IN('ABIERTA','EN_REVISION','CONCILIADA')
 OR nullif(trim(d->>'notas'),'') IS NULL OR length(d->>'notas')>3000
 OR NOT EXISTS(SELECT 1 FROM public.perfiles WHERE id=(d->>'responsable_id')::uuid AND aprobado AND rol IN('admin','campo'))
 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 SELECT * INTO old_ FROM public.revisiones_operativas WHERE tipo=d->>'tipo' AND registro_id=d->>'registro_id' FOR UPDATE;
 IF FOUND AND old_.version IS DISTINCT FROM (d->>'expected_version')::bigint THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 IF NOT FOUND AND NOT EXISTS(SELECT 1 FROM public.ganpro_pending_records() p WHERE p.tipo=d->>'tipo' AND p.id=d->>'registro_id') THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 IF d->>'estado'='CONCILIADA' AND EXISTS(SELECT 1 FROM public.ganpro_pending_records() p WHERE p.tipo=d->>'tipo' AND p.id=d->>'registro_id')
 THEN RAISE EXCEPTION 'GANPRO_PENDING_RECONCILIATION'; END IF;
 INSERT INTO public.revisiones_operativas(tipo,registro_id,responsable_id,estado,notas)
 VALUES(d->>'tipo',d->>'registro_id',(d->>'responsable_id')::uuid,d->>'estado',d->>'notas')
 ON CONFLICT(tipo,registro_id) DO UPDATE SET responsable_id=EXCLUDED.responsable_id,estado=EXCLUDED.estado,notas=EXCLUDED.notas,version=public.ganpro_next_sync_ms()
 RETURNING id INTO ident;
 RETURN jsonb_build_object('id',ident,'message','Responsable y seguimiento registrados; datos originales conservados');
END $$;
ALTER TABLE public.dispositivos_campo ADD COLUMN ultimo_intercambio bigint,ADD COLUMN ultima_accion text;
ALTER FUNCTION public.ganpro_device_exchange(text,text,bigint,jsonb) RENAME TO ganpro_device_exchange_v83;
CREATE FUNCTION public.ganpro_device_exchange(p_hash text,p_action text,p_since bigint DEFAULT 0,p_changes jsonb DEFAULT '{}') RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,extensions AS $$
DECLARE result jsonb;
BEGIN
 result=public.ganpro_device_exchange_v83(p_hash,p_action,p_since,p_changes);
 UPDATE public.dispositivos_campo SET ultimo_intercambio=public.ganpro_now_ms(),ultima_accion=p_action WHERE token_hash=p_hash;
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_pending_records(),public.ganpro_review_save(jsonb),
 public.ganpro_device_exchange_v83(text,text,bigint,jsonb),public.ganpro_device_exchange(text,text,bigint,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.ganpro_device_exchange(text,text,bigint,jsonb) TO service_role;
CREATE OR REPLACE FUNCTION public.ganpro_management_sections(p_keys text[]) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,public,extensions AS $$
DECLARE result jsonb:='{}'; t text; key_ text; rows_ jsonb; BEGIN
 IF public.ganpro_rol() IS NULL THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF p_keys IS NULL OR NOT p_keys<@ARRAY['insumos','partidas','consumos','ciclos','pastoreo','cierres','bancos','extractos','documentos'] THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 FOR t,key_ IN SELECT * FROM (VALUES('insumos_campo','insumos'),('insumo_partidas','partidas'),('insumo_movimientos','consumos'),
 ('repro_ciclos','ciclos'),('planes_pastoreo','pastoreo'),('inventario_cierres','cierres'),('banco_lineas','bancos'),
 ('banco_extractos','extractos'),('documentos_comprobantes','documentos')) v WHERE column2=ANY(p_keys) LOOP
  IF t='repro_ciclos' THEN
   SELECT coalesce(jsonb_agg(to_jsonb(c)||jsonb_build_object('crias',(SELECT coalesce(jsonb_agg(to_jsonb(child)),'[]') FROM public.repro_crias child WHERE child.ciclo_id=c.id))),'[]') INTO rows_ FROM public.repro_ciclos c;
  ELSE
  EXECUTE format('SELECT coalesce(jsonb_agg(to_jsonb(x)-''path''-''sha256''),''[]'') FROM public.%I x',t) INTO rows_;
  END IF;
  result=result||jsonb_build_object(key_,rows_);
 END LOOP;
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_management_sections(text[]) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.ganpro_management_sections(text[]) TO authenticated;
NOTIFY pgrst, 'reload schema';
CREATE FUNCTION public.ganpro_opening_review(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
DECLARE animal public.animals; ts bigint:=(d->>'fecha')::bigint;
BEGIN
 IF public.ganpro_rol() IS DISTINCT FROM 'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_assert_open(ts);
 SELECT * INTO animal FROM public.animals WHERE id=d->>'id' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 IF animal.server_updated_at IS DISTINCT FROM (d->>'expected_version')::bigint THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 IF nullif(trim(d->>'motivo'),'') IS NULL OR length(d->>'motivo')>1000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF EXISTS(SELECT 1 FROM public.eventos WHERE animal_id=animal.id AND tipo IN('COMPRA','NACIMIENTO','ALTA_INICIAL')) THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 IF animal.fecha_nacimiento>ts OR EXISTS(SELECT 1 FROM public.eventos WHERE animal_id=animal.id AND timestamp<ts AND tipo NOT IN('GENEALOGIA','IDENTIFICACION')) THEN RAISE EXCEPTION 'GANPRO_DATE_ORDER'; END IF;
 INSERT INTO public.eventos(animal_id,tipo,timestamp,notas) VALUES(animal.id,'ALTA_INICIAL',ts,'Existencia inicial respaldada: '||(d->>'motivo'));
 RETURN jsonb_build_object('id',animal.id,'message','Existencia inicial respaldada; sin compra, nacimiento ni caja inventados');
END $$;
CREATE FUNCTION public.ganpro_weight_discard(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
DECLARE weight public.eventos;
BEGIN
 IF public.ganpro_rol() IS DISTINCT FROM 'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 SELECT * INTO weight FROM public.eventos WHERE id=d->>'id' AND tipo='PESAJE_INCOMPLETO' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 IF weight.server_updated_at IS DISTINCT FROM (d->>'expected_version')::bigint THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 IF nullif(trim(d->>'motivo'),'') IS NULL OR length(d->>'motivo')>1000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 UPDATE public.eventos SET tipo='PESAJE_DESCARTADO',notas=concat_ws(' · ',notas,'Registro inválido descartado del análisis: '||(d->>'motivo')) WHERE id=weight.id;
 RETURN jsonb_build_object('id',weight.animal_id,'message','Registro excluido con respaldo, conservando valor y fecha originales');
END $$;
CREATE FUNCTION public.ganpro_health_recipients_review(d jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,public,extensions AS $$
DECLARE log public.operation_logs; ids text[];
BEGIN
 IF public.ganpro_rol() IS DISTINCT FROM 'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 SELECT * INTO log FROM public.operation_logs WHERE id=d->>'id' AND NOT receptores_fijados FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_NOT_FOUND'; END IF;
 IF log.server_updated_at IS DISTINCT FROM (d->>'expected_version')::bigint THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 PERFORM public.ganpro_assert_open(log.fecha_aplicacion);
 IF jsonb_typeof(d->'animal_ids') IS DISTINCT FROM 'array' OR nullif(trim(d->>'motivo'),'') IS NULL OR length(d->>'motivo')>1000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 SELECT array_agg(value) INTO ids FROM jsonb_array_elements_text(d->'animal_ids');
 IF coalesce(cardinality(ids),0) NOT BETWEEN 1 AND 2000 OR EXISTS(SELECT 1 FROM unnest(ids) i GROUP BY i HAVING count(*)>1) THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 IF (log.animal_id IS NOT NULL AND (cardinality(ids)<>1 OR ids[1]<>log.animal_id)) OR EXISTS(SELECT 1 FROM unnest(ids) i WHERE NOT EXISTS(
 SELECT 1 FROM public.ganpro_animals_at(log.fecha_aplicacion) a WHERE a.id=i AND (log.lote_id IS NULL OR a.lote_id=log.lote_id))) THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 INSERT INTO public.aplicacion_animales(aplicacion_id,animal_id) SELECT log.id,i FROM unnest(ids) i ON CONFLICT(aplicacion_id,animal_id) DO NOTHING;
 IF EXISTS(SELECT 1 FROM public.aplicacion_animales WHERE aplicacion_id=log.id AND NOT animal_id=ANY(ids)) THEN RAISE EXCEPTION 'GANPRO_CONFLICT'; END IF;
 UPDATE public.operation_logs SET receptores_fijados=true,cantidad_animales=cardinality(ids),
 respaldo_destinatarios=d->>'motivo' WHERE id=log.id;
 RETURN jsonb_build_object('id',log.id,'message','Destinatarios históricos fijados; fecha, retiro, insumos y costo originales conservados');
END $$;
REVOKE ALL ON FUNCTION public.ganpro_opening_review(jsonb),public.ganpro_weight_discard(jsonb),public.ganpro_health_recipients_review(jsonb) FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
