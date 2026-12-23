import {z} from 'zod';
import {mesKey} from '@/lib/calc/fechas';
import type {MovimientoFinanciero} from '@/lib/db/types';
const decimal=z.string().regex(/^\d{1,12}(\.\d{1,2})?$/).refine(value=>Number(value)>0);
export const budgetLineSchema=z.object({
 mes:z.string().regex(/^\d{4}-(0[1-9]|1[0-2])$/),tipo:z.enum(['INGRESO','GASTO']),
 categoria:z.string().trim().min(1).max(100).transform(value=>value.toUpperCase()),
 unidad:z.enum(['KG','CABEZA','IMPORTE']),cantidad:decimal,precio:decimal,
}).refine(line=>line.unidad!=='CABEZA'||Number.isInteger(Number(line.cantidad)),{path:['cantidad'],message:'La cantidad de cabezas debe ser entera.'}).refine(line=>line.unidad!=='IMPORTE'||Number(line.cantidad)===1,{path:['cantidad'],message:'Para un importe directo, la cantidad debe ser 1.'});
export const budgetInput=z.object({
 titulo:z.string().trim().min(1).max(200),parent_id:z.string().optional(),lote_id:z.string().optional(),
 notas:z.string().trim().min(1).max(3000),lineas:z.array(budgetLineSchema).min(1).max(120),
});
export const budgetSchema=budgetInput.superRefine((value,ctx)=>{
 const keys=value.lineas.map(line=>[line.mes,line.tipo,line.categoria].join(':'));
 if(new Set(keys).size!==keys.length)ctx.addIssue({code:'custom',path:['lineas'],message:'Usá una línea por mes, tipo y categoría para evitar contar lo real dos veces.'});
});
export interface Budget{
 id:string;parent_id:string|null;titulo:string;lote_id:string|null;notas:string;fecha:number;
 lineas:(z.infer<typeof budgetLineSchema>&{monto:string})[];
}
/** Same accrual sources as economic results; missing physical quantities never become zero. */
export function compareBudget(budget:Budget,records:MovimientoFinanciero[]){
 const scope=records.filter(row=>!budget.lote_id||row.lote_id===budget.lote_id);
 const matched=new Set<string>();
 const lines=budget.lineas.map(line=>{
  const rows=scope.filter(row=>mesKey(row.fecha)===line.mes&&row.tipo===line.tipo&&row.categoria===line.categoria);
  rows.forEach(row=>matched.add(row.id));
  const actual=rows.reduce((sum,row)=>sum+Math.round(row.monto*100),0)/100;
  const physical=rows.map(row=>line.unidad==='KG'?(row.kg_facturados==null?null:Number(row.kg_facturados)):line.unidad==='CABEZA'?row.cabezas:null);
  const covered=rows.length>0&&line.unidad!=='IMPORTE'&&physical.every(value=>value!=null&&Number.isFinite(value)&&value>0);
  const quantity=covered?physical.reduce<number>((sum,value)=>sum+value!,0):null;
  const planned=Number(line.monto),volume=quantity==null?null:Math.round((quantity-Number(line.cantidad))*Number(line.precio)*100)/100;
  return {...line,actual,variance:Math.round((actual-planned)*100)/100,quantity,volume,
   price:volume==null?null:Math.round((actual-planned-volume)*100)/100,records:rows};
 });
 const months=new Set(budget.lineas.map(line=>line.mes));
 return {lines,unplanned:scope.filter(row=>months.has(mesKey(row.fecha))&&!matched.has(row.id))};
}
