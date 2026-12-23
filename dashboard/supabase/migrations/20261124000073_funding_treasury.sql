BEGIN;
ALTER FUNCTION public.ganpro_treasury_snapshot(bigint) RENAME TO ganpro_treasury_snapshot_v62;
CREATE FUNCTION public.ganpro_treasury_snapshot(p_as_of bigint DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE result jsonb; cutoff bigint; commitments jsonb; BEGIN
 result=public.ganpro_treasury_snapshot_v62(p_as_of);
 cutoff=(result->>'as_of')::bigint;
 SELECT coalesce(jsonb_agg(jsonb_build_object('id','capital:'||q.id,'tipo','GASTO','categoria','CAPITAL',
 'fecha',q.fecha,'vencimiento',q.vencimiento,'contraparte',q.acreedor,'descripcion','Capital pendiente del préstamo',
 'comprobante',NULL,'monto',q.principal::text,'pagado',(q.principal-q.pending)::text,'pendiente',q.pending::text)),'[]')
 INTO commitments FROM (
  SELECT f.*,f.principal-coalesce((SELECT sum(m.capital) FROM public.movimientos_capital m
   JOIN public.asientos_caja a ON a.id=m.asiento_id WHERE m.financiamiento_id=f.id AND m.tipo='CAPITAL'
   AND a.fecha<=cutoff AND (m.anulado_en IS NULL OR m.anulado_en>cutoff)),0) pending
  FROM public.financiamientos f WHERE f.fecha<=cutoff AND (f.anulado_en IS NULL OR f.anulado_en>cutoff)
 ) q WHERE q.pending>0;
 RETURN jsonb_set(result,'{documentos}',(result->'documentos')||commitments);
END $$;
REVOKE ALL ON FUNCTION public.ganpro_treasury_snapshot_v62(bigint),public.ganpro_treasury_snapshot(bigint) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.ganpro_treasury_snapshot_v62(bigint) FROM authenticated;
GRANT EXECUTE ON FUNCTION public.ganpro_treasury_snapshot(bigint) TO authenticated;
COMMIT;
