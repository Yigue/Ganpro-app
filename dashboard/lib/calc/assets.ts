import {businessMonthStart,mesKey} from './fechas';
import type {MovimientoFinanciero} from '@/lib/db/types';
export interface CompanyAsset{
 id:string;nombre:string;valor_origen:string|number;valor_residual:string|number;
 vida_util_meses:number;primer_mes:string;notas:string|null;created_at:number;
}
const cents=(amount:string|number)=>BigInt(Math.round(Number(amount)*100));
/** Declared straight-line monthly charge, with the cent remainder in the last installment. */
export function assetExpenses(assets:CompanyAsset[],until:number):MovimientoFinanciero[]{
 return assets.flatMap(asset=>{
  const basis=cents(asset.valor_origen)-cents(asset.valor_residual);
  const monthly=basis/BigInt(asset.vida_util_meses);
  const [year,month]=asset.primer_mes.split('-').map(Number);
  const records:MovimientoFinanciero[]=[];
  for(let index=0;index<asset.vida_util_meses;index++){
   const end=businessMonthStart(year,month+index)-1;
   if(end>until)break;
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
}
