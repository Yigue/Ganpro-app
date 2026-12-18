BEGIN;
CREATE TABLE public.dispositivos_campo(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),usuario_id uuid NOT NULL REFERENCES public.perfiles(id),
 nombre text NOT NULL CHECK(length(nombre) BETWEEN 1 AND 120),token_hash text NOT NULL UNIQUE,
 revocado_en bigint,created_at bigint NOT NULL DEFAULT public.ganpro_now_ms()
);
ALTER TABLE public.dispositivos_campo ENABLE ROW LEVEL SECURITY;
CREATE POLICY device_admin ON public.dispositivos_campo FOR SELECT TO authenticated
 USING(public.ganpro_rol()='admin');
CREATE FUNCTION public.ganpro_device_register(p_user uuid,p_name text,p_key uuid DEFAULT gen_random_uuid()) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE token text:=encode(gen_random_bytes(32),'hex'); device uuid; receipt public.command_receipts; result jsonb;
 fingerprint text:=encode(sha256(convert_to(jsonb_build_object('user',p_user,'name',p_name)::text,'UTF8')),'hex'); BEGIN
 IF public.ganpro_rol()<>'admin' OR public.ganpro_rol() IS NULL THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_lock();
 SELECT * INTO receipt FROM public.command_receipts WHERE id=p_key;
 IF FOUND THEN
  IF receipt.actor_id<>auth.uid() OR receipt.command<>'config.device-register' OR receipt.fingerprint<>fingerprint THEN RAISE EXCEPTION 'GANPRO_IDEMPOTENCY_CONFLICT'; END IF;
  RETURN receipt.result;
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.perfiles WHERE id=p_user AND aprobado AND rol IN('admin','campo')) THEN RAISE EXCEPTION 'GANPRO_INVALID_REFERENCE'; END IF;
 INSERT INTO public.dispositivos_campo(usuario_id,nombre,token_hash)
 VALUES(p_user,trim(p_name),encode(sha256(convert_to(token,'UTF8')),'hex')) RETURNING id INTO device;
 result=jsonb_build_object('id',device,'token',token);
 INSERT INTO public.command_receipts(id,actor_id,command,fingerprint,result) VALUES(p_key,auth.uid(),'config.device-register',fingerprint,result);
 RETURN result;
END $$;
CREATE FUNCTION public.ganpro_device_revoke(p_id uuid) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
BEGIN
 IF public.ganpro_rol()<>'admin' OR public.ganpro_rol() IS NULL THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 UPDATE public.dispositivos_campo SET revocado_en=public.ganpro_now_ms() WHERE id=p_id;
END $$;
CREATE FUNCTION public.ganpro_device_exchange(p_hash text,p_action text,p_since bigint DEFAULT 0,p_changes jsonb DEFAULT '{}') RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE device public.dispositivos_campo; result jsonb; operator_role text; BEGIN
 PERFORM public.ganpro_lock();
 SELECT d.* INTO device FROM public.dispositivos_campo d JOIN public.perfiles p ON p.id=d.usuario_id
 WHERE d.token_hash=p_hash AND d.revocado_en IS NULL AND p.aprobado AND p.rol IN('admin','campo');
 IF NOT FOUND THEN RAISE EXCEPTION 'GANPRO_UNAUTHORIZED'; END IF;
 PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',device.usuario_id,'role','authenticated')::text,true);
 PERFORM set_config('ganpro.device',device.id::text,true);
 operator_role=public.ganpro_rol();
 IF p_action='ping' THEN RETURN jsonb_build_object('ok',true,'timestamp',public.ganpro_now_ms()); END IF;
 IF p_action='command' THEN
  IF p_changes->>'device_id' IS DISTINCT FROM device.id::text THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
  IF p_changes->>'name' NOT IN('finance.document','health.apply','health.apply-many','stock.movement','stock.generic','stock.readings','stock.save','repro.stage')
  THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
  RETURN public.ganpro_command(p_changes->>'name',(p_changes->>'key')::uuid,p_changes->'data');
 END IF;
 IF p_action='push' THEN
  PERFORM public.ganpro_sync_push(p_changes,p_since);
  RETURN jsonb_build_object('ok',true);
 END IF;
 IF p_action='pull' THEN
  result=public.ganpro_sync_pull(p_since);
  RETURN result||jsonb_build_object('ganpro',jsonb_build_object(
   'role',operator_role,'deviceId',device.id,'asOf',public.ganpro_now_ms(),
   'withdrawals',(SELECT coalesce(jsonb_agg(jsonb_build_object('animalId',a.id,'until',l.until)),'[]')
    FROM public.animals a JOIN LATERAL(
     SELECT max(fecha_fin_carencia) until FROM public.operation_logs log
     WHERE log.fecha_fin_carencia>public.ganpro_now_ms() AND log.fecha_aplicacion<=public.ganpro_now_ms()
     AND (log.animal_id=a.id OR EXISTS(SELECT 1 FROM public.aplicacion_animales r WHERE r.aplicacion_id=log.id AND r.animal_id=a.id))
    ) l ON l.until IS NOT NULL),
   'healthSupplies',(SELECT coalesce(jsonb_agg(jsonb_build_object('id',id,'operationId',operation_id,'unit',unidad)),'[]') FROM public.insumos_campo WHERE tipo='MEDICAMENTO'),
   'batches',(SELECT coalesce(jsonb_agg(jsonb_build_object('id',id,'supplyId',insumo_id,'name',nombre,'quantity',cantidad::float8,'expiresAt',caducidad)),'[]') FROM public.insumo_partidas WHERE cantidad>0),
   'treasury',CASE WHEN operator_role='admin' THEN public.ganpro_treasury_snapshot() ELSE NULL END));
 END IF;
 RAISE EXCEPTION 'GANPRO_INVALID_INPUT';
END $$;
REVOKE ALL ON FUNCTION public.ganpro_device_register(uuid,text,uuid),public.ganpro_device_revoke(uuid),public.ganpro_device_exchange(text,text,bigint,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ganpro_device_register(uuid,text,uuid),public.ganpro_device_revoke(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.ganpro_device_exchange(text,text,bigint,jsonb) TO service_role;
CREATE OR REPLACE FUNCTION public.ganpro_command(p_name text,p_key uuid,p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE cached public.command_receipts; result jsonb; fingerprint text; BEGIN
 IF public.ganpro_rol()<>'admin' AND p_data->>'pagado' IS NOT NULL
 AND coalesce((p_data->>'pagado')::numeric,0)<>0 THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_lock();
 IF auth.uid() IS NULL OR coalesce(public.ganpro_rol(),'') NOT IN('admin','campo') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF (p_name LIKE 'bank.%' OR p_name IN('inventory.close','config.categories','finance.account','finance.settle','finance.transfer','finance.reverse','finance.void','finance.close','finance.adopt')) AND public.ganpro_rol()<>'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF p_key IS NULL OR p_data IS NULL OR octet_length(p_data::text)>4000000 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 fingerprint=encode(sha256(convert_to(p_name||':'||p_data::text,'UTF8')),'hex');
 SELECT * INTO cached FROM public.command_receipts WHERE id=p_key;
 IF FOUND THEN
  IF cached.actor_id<>auth.uid() OR cached.command<>p_name OR cached.fingerprint<>fingerprint THEN RAISE EXCEPTION 'GANPRO_IDEMPOTENCY_CONFLICT'; END IF;
  RETURN cached.result;
 END IF;
 PERFORM set_config('ganpro.command',p_name,true);PERFORM set_config('ganpro.command_key',p_key::text,true);
 CASE p_name
 WHEN 'config.paddock' THEN result=public.ganpro_paddock_save(p_data);
 WHEN 'repro.service' THEN result=public.ganpro_service_create(p_data);
 WHEN 'stock.lot-save' THEN result=public.ganpro_lot_save(p_data);
 WHEN 'health.schedule-status' THEN result=public.ganpro_schedule_status(p_data);
 WHEN 'stock.generic' THEN result=public.ganpro_stock_generic(p_data);
 WHEN 'stock.readings' THEN result=public.ganpro_stock_readings(p_data);
 WHEN 'config.categories' THEN result=public.ganpro_config_categories(p_data);
 WHEN 'scenario.close' THEN result=public.ganpro_scenario_close(p_data);
 WHEN 'supply.open' THEN result=public.ganpro_supply_open(p_data);
 WHEN 'supply.purchase' THEN result=public.ganpro_supply_purchase(p_data);
 WHEN 'supply.consume' THEN result=public.ganpro_supply_consume(p_data);
 WHEN 'nutrition.formula' THEN result=public.ganpro_nutrition_formula(p_data);
 WHEN 'nutrition.deliver' THEN result=public.ganpro_nutrition_deliver(p_data);
 WHEN 'repro.cycle' THEN result=public.ganpro_repro_cycle(p_data);
 WHEN 'repro.stage' THEN result=public.ganpro_repro_stage(p_data);
 WHEN 'grazing.plan' THEN result=public.ganpro_grazing_plan(p_data);
 WHEN 'grazing.start' THEN result=public.ganpro_grazing_stage(p_data,false);
 WHEN 'grazing.finish' THEN result=public.ganpro_grazing_stage(p_data,true);
 WHEN 'inventory.close' THEN result=public.ganpro_inventory_close(p_data);
 WHEN 'bank.import' THEN result=public.ganpro_bank_import(p_data);
 WHEN 'bank.match' THEN result=public.ganpro_bank_match(p_data);
 WHEN 'scenario.save' THEN result=public.ganpro_scenario_save(p_data);
 WHEN 'document.attach' THEN result=public.ganpro_document_attach(p_data);

 WHEN 'stock.save' THEN result=public.ganpro_stock_save(p_data);
 WHEN 'stock.recat' THEN result=public.ganpro_stock_recat(p_data);
 WHEN 'stock.import' THEN result=public.ganpro_stock_import(p_data);
 WHEN 'stock.movement' THEN result=public.ganpro_stock_movement(p_data);
 WHEN 'finance.adopt' THEN result=public.ganpro_finance_adopt(p_data);
 WHEN 'finance.document' THEN result=public.ganpro_finance_document(p_data);
 WHEN 'finance.settle' THEN result=public.ganpro_finance_settle(p_data);
 WHEN 'finance.account' THEN result=public.ganpro_cash_account(p_data);
 WHEN 'finance.transfer' THEN result=public.ganpro_cash_transfer(p_data);
 WHEN 'finance.reverse' THEN result=public.ganpro_cash_reverse(p_data);
 WHEN 'finance.close' THEN result=public.ganpro_cash_close(p_data);
 WHEN 'finance.void' THEN result=public.ganpro_finance_void(p_data);
 WHEN 'map.save' THEN result=public.ganpro_map_save(p_data);
 WHEN 'health.apply' THEN result=public.ganpro_health_apply(p_data);
 WHEN 'batch' THEN result=public.ganpro_apply_batch(p_data);
 ELSE RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END CASE;
 INSERT INTO public.command_receipts(id,actor_id,command,fingerprint,result) VALUES(p_key,auth.uid(),p_name,fingerprint,result);
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_command(text,uuid,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ganpro_command(text,uuid,jsonb) TO authenticated;

COMMIT;
