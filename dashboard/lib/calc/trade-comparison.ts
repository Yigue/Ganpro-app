import type {EscenarioLinea} from '@/lib/db/types-planning';
import type {MovimientoFinanciero} from '@/lib/db/types';
/** Plans quote gross live kg. Keep invoiced prices separate from the return per live kg. */
export function tradeComparison(plan:EscenarioLinea,real:MovimientoFinanciero){
 const plannedKg=plan.kg==null?null:plan.kg*plan.cabezas;
 const livePrice=real.kg&&real.kg>0?Number(real.monto)/real.kg:null;
 const invoicePrice=real.modalidad_precio==='KG'&&real.kg_facturados&&Number(real.kg_facturados)>0
  ?Number(real.monto)/Number(real.kg_facturados):null;
 return {
  plannedKg,livePrice,invoicePrice,
  headPrice:real.modalidad_precio==='CABEZA'&&real.cabezas?Number(real.monto)/real.cabezas:null,
  kgDifference:real.kg==null||plannedKg==null?null:real.kg-plannedKg,
  priceDifference:livePrice==null||plan.precio_kg==null?null:livePrice-plan.precio_kg,
  amountDifference:plan.monto==null?null:Number(real.monto)-plan.monto,
 };
}
