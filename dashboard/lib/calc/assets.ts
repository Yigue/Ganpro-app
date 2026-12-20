import {businessMonthStart,mesKey} from './fechas';
import type {MovimientoFinanciero} from '@/lib/db/types';
import type {AssetEvent} from '@/lib/finance/asset-lifecycle';
export interface CompanyAsset{
 id:string;nombre:string;valor_origen:string|number;valor_residual:string|number;
 vida_util_meses:number;primer_mes:string;notas:string|null;created_at:number;
 movimiento_id?:string|null;fecha_adquisicion?:number|null;anulado_en?:number|null;server_updated_at?:number;
}
const cents=(amount:string|number)=>BigInt(Math.round(Number(amount)*100));
/** Declared straight-line monthly charge, with the cent remainder in the last installment. */
export function assetExpenses(assets:CompanyAsset[],until:number,events:AssetEvent[]=[]):MovimientoFinanciero[]{
 return assets.filter(asset=>!asset.anulado_en||asset.anulado_en>until).flatMap(asset=>{
  const history=events.filter(event=>event.activo_id===asset.id&&event.fecha<=until&&(!event.anulado_en||event.anulado_en>until)).sort((a,b)=>a.fecha-b.fecha);
  const disposed=history.find(event=>event.tipo==='VENTA'||event.tipo==='BAJA');
  const phases=[asset,...history.filter(event=>event.tipo==='REVALUACION').map(event=>({...asset,
   valor_origen:event.valor_origen!,valor_residual:event.valor_residual!,vida_util_meses:event.vida_util_meses!,primer_mes:event.primer_mes!,
  }))];
  return phases.flatMap((phase,phaseIndex)=>{
  const next=phases[phaseIndex+1];
  const nextStart=next?businessMonthStart(...monthParts(next.primer_mes)):Infinity;
  const asset=phase;
  const basis=cents(asset.valor_origen)-cents(asset.valor_residual);
  const monthly=basis/BigInt(asset.vida_util_meses);
  const [year,month]=asset.primer_mes.split('-').map(Number);
  const records:MovimientoFinanciero[]=[];
  for(let index=0;index<asset.vida_util_meses;index++){
   const end=businessMonthStart(year,month+index)-1;
   if(end>until||end>=nextStart||end>=(disposed?.fecha??Infinity))break;
   const amount=index===asset.vida_util_meses-1?basis-monthly*BigInt(index):monthly;
   if(amount<=0n)continue;
   records.push({
    id:'amortizacion:'+asset.id+':'+mesKey(end),created_at:asset.created_at,updated_at:asset.created_at,
    tipo:'GASTO',categoria:'AMORTIZACION',lote_id:null,animal_id:null,monto:Number(amount)/100,fecha:end,
    descripcion:'Amortización mensual calculada: '+asset.nombre,comprobante:null,dte_numero:null,
    cabezas:null,kg:null,categoria_animal:null,renspa_destino:null,dte_estado:null,fecha_cobro:null,cobrado:false,
   });
  }
  return records;
  });
 });
}
const monthParts=(month:string):[number,number]=>{const [year,value]=month.split('-').map(Number);return [year,value-1];};

/** Disposal contributes only the gain/loss; the full sale remains a capital cash/document flow. */
export function assetResults(events:AssetEvent[],until:number):MovimientoFinanciero[]{
 return events.filter(event=>event.tipo!=='REVALUACION'&&event.fecha<=until&&(!event.anulado_en||event.anulado_en>until)&&Number(event.resultado)!==0).map(event=>({
  id:'resultado-activo:'+event.id,tipo:Number(event.resultado)>0?'INGRESO':'GASTO',categoria:'RESULTADO_ACTIVO',
  monto:Math.abs(Number(event.resultado)),fecha:event.fecha,descripcion:event.notas,lote_id:null,animal_id:null,
  comprobante:null,dte_numero:null,cabezas:null,kg:null,categoria_animal:null,renspa_destino:null,dte_estado:null,
  fecha_cobro:null,cobrado:false,created_at:event.fecha,updated_at:event.fecha,
 }));
}
