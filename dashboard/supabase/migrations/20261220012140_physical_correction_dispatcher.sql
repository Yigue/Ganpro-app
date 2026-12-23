BEGIN;
CREATE OR REPLACE FUNCTION public.ganpro_command(p_name text,p_key uuid,p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,extensions AS $$
DECLARE cached public.command_receipts; result jsonb; fingerprint text; BEGIN
 IF public.ganpro_rol()<>'admin' AND p_data->>'pagado' IS NOT NULL
 AND coalesce((p_data->>'pagado')::numeric,0)<>0 THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 PERFORM public.ganpro_lock();
 IF auth.uid() IS NULL OR coalesce(public.ganpro_rol(),'') NOT IN('admin','campo') THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF (p_name LIKE 'bank.%' OR p_name LIKE 'company.%' OR p_name IN('stock.movement-reverse','repro.birth-reverse','inventory.close','config.categories','company.funding','company.reverse','company.asset-open','stock.opening-review','stock.weight-discard','health.recipients-review','operations.review','budget.save','finance.retention-use','finance.liquidate','finance.offset','finance.offset-reverse','stock.weight-review','finance.account','finance.settle','finance.transfer','finance.reverse','finance.void','finance.close','finance.adopt')) AND public.ganpro_rol()<>'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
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
 WHEN 'health.apply-many' THEN result=public.ganpro_health_apply_many(p_data);
 WHEN 'health.apply' THEN result=public.ganpro_health_apply(p_data);
 WHEN 'company.funding' THEN result=public.ganpro_company_funding(p_data);
 WHEN 'counterparty.save' THEN result=public.ganpro_counterparty_save(p_data);
 WHEN 'analysis.save' THEN result=public.ganpro_analysis_save(p_data);
 WHEN 'company.reverse' THEN result=public.ganpro_company_reverse(p_data);
 WHEN 'company.asset-open' THEN result=public.ganpro_asset_open(p_data);
 WHEN 'stock.weight-review' THEN result=public.ganpro_weight_review(p_data);
 WHEN 'finance.liquidate' THEN result=public.ganpro_finance_liquidate(p_data);
 WHEN 'finance.offset' THEN result=public.ganpro_finance_offset(p_data);
 WHEN 'finance.offset-reverse' THEN result=public.ganpro_offset_reverse(p_data);
 WHEN 'budget.save' THEN result=public.ganpro_budget_save(p_data);
 WHEN 'company.asset-purchase' THEN result=public.ganpro_asset_purchase(p_data);
 WHEN 'company.asset-revalue' THEN result=public.ganpro_asset_revalue(p_data);
 WHEN 'company.asset-dispose' THEN result=public.ganpro_asset_dispose(p_data);
 WHEN 'company.asset-reverse' THEN result=public.ganpro_asset_reverse(p_data);
 WHEN 'repro.acquired' THEN result=public.ganpro_acquired_pregnancy(p_data);
 WHEN 'repro.birth' THEN result=public.ganpro_repro_birth(p_data);
 WHEN 'repro.parentage' THEN result=public.ganpro_parentage(p_data);
 WHEN 'operations.review' THEN result=public.ganpro_review_save(p_data);
 WHEN 'finance.retention-use' THEN result=public.ganpro_retention_use(p_data);
 WHEN 'stock.opening-review' THEN result=public.ganpro_opening_review(p_data);
 WHEN 'stock.weight-discard' THEN result=public.ganpro_weight_discard(p_data);
 WHEN 'health.recipients-review' THEN result=public.ganpro_health_recipients_review(p_data);
 WHEN 'company.asset-cancel' THEN result=public.ganpro_asset_cancel(p_data);
 WHEN 'stock.movement-reverse' THEN result=public.ganpro_physical_reverse(p_data);
 WHEN 'repro.birth-reverse' THEN result=public.ganpro_repro_birth_reverse(p_data);
 WHEN 'batch' THEN result=public.ganpro_apply_batch(p_data);
 ELSE RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END CASE;
 INSERT INTO public.command_receipts(id,actor_id,command,fingerprint,result) VALUES(p_key,auth.uid(),p_name,fingerprint,result);
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.ganpro_command(text,uuid,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.ganpro_command(text,uuid,jsonb) TO authenticated;

CREATE OR REPLACE FUNCTION public.ganpro_v1_capabilities() RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public,extensions AS $$
BEGIN
 IF public.ganpro_rol() IS NULL THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 RETURN jsonb_build_object('version',96,'physical_corrections',true,'liquidations',true,'device_commands',true,'measurements',true,'company',true,'analysis',true);
END $$;
GRANT EXECUTE ON FUNCTION public.ganpro_v1_capabilities() TO authenticated;
CREATE OR REPLACE FUNCTION public.ganpro_operations_status(p_kind text DEFAULT 'PESO',p_after text DEFAULT '',p_limit int DEFAULT 50) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,public,extensions AS $$
DECLARE rows_ jsonb; totals jsonb; receipts jsonb; devices jsonb; reviews jsonb;
BEGIN
 IF public.ganpro_rol() IS DISTINCT FROM 'admin' THEN RAISE EXCEPTION 'GANPRO_FORBIDDEN'; END IF;
 IF p_kind IS NULL OR p_kind NOT IN('PESO','ALTA','SANIDAD','FINANZAS') OR p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 100 OR p_after IS NULL OR length(p_after)>200 THEN RAISE EXCEPTION 'GANPRO_INVALID_INPUT'; END IF;
 SELECT coalesce(jsonb_agg(to_jsonb(p) ORDER BY id),'[]') INTO rows_ FROM(SELECT * FROM public.ganpro_pending_records() WHERE tipo=p_kind AND id>p_after ORDER BY id LIMIT p_limit) p;
 SELECT coalesce(jsonb_object_agg(tipo,n),'{}') INTO totals FROM(SELECT tipo,count(*) n FROM public.ganpro_pending_records() GROUP BY tipo) p;
 SELECT coalesce(jsonb_agg(to_jsonb(p)),'[]') INTO receipts FROM(SELECT id,command,actor_id,created_at FROM public.command_receipts WHERE command<>'config.device-register' ORDER BY created_at DESC,id DESC LIMIT 30) p;
 SELECT coalesce(jsonb_agg(jsonb_build_object('id',id,'nombre',nombre,'usuario_id',usuario_id,'revocado_en',revocado_en,'ultimo_intercambio',ultimo_intercambio,'ultima_accion',ultima_accion)),'[]') INTO devices FROM public.dispositivos_campo;
 SELECT coalesce(jsonb_agg(to_jsonb(p)),'[]') INTO reviews FROM public.revisiones_operativas p;
 RETURN jsonb_build_object('version',96,'fecha',public.ganpro_now_ms(),'tipo',p_kind,'filas',rows_,'totales',totals,'recibos',receipts,'dispositivos',devices,'revisiones',reviews);
END $$;
REVOKE ALL ON FUNCTION public.ganpro_operations_status(text,text,int) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.ganpro_operations_status(text,text,int) TO authenticated;
NOTIFY pgrst, 'reload schema';
COMMIT;
