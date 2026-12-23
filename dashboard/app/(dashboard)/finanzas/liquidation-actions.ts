'use server';
import {z} from 'zod';
import {crearAccion,fechaOperacionMs} from '@/lib/db/actions';
import {runOperation} from '@/lib/commands/rpc';
import {operationMessage} from '@/lib/commands/message';
import {compensationSchema,deductionSchema,liquidationSchema} from '@/lib/finance/settlement';
import {amountSchema,daySchema,textSchema} from '@/lib/commands/finance-input';
const routes=['/','/finanzas','/finanzas/analisis','/costos','/gestion','/movimientos'];
export const compensateDocuments=crearAccion(compensationSchema,async(data,client)=>
 operationMessage(await runOperation(client,'finance.offset',{...data,fecha:fechaOperacionMs(data.fecha)})),
 {name:'finance.offset',roles:['admin'],revalidate:routes});
const single=liquidationSchema.omit({items:true}).merge(deductionSchema);
export const liquidateSale=crearAccion(single,async(data,client)=>{
 const {movimiento_id,fecha,motivo,...item}=data;
 return operationMessage(await runOperation(client,'finance.liquidate',{
  movimiento_id,fecha:fechaOperacionMs(fecha),motivo,items:[item],
 }));
},{name:'finance.liquidate',roles:['admin'],revalidate:routes});
export const reverseCompensation=crearAccion(z.object({id:textSchema,fecha:daySchema,motivo:textSchema.max(2000)}),
 async(data,client)=>operationMessage(await runOperation(client,'finance.offset-reverse',{...data,fecha:fechaOperacionMs(data.fecha)})),
 {name:'finance.offset-reverse',roles:['admin'],revalidate:routes});
export const applyRetention=crearAccion(z.object({retencion_id:textSchema,gasto_id:textSchema,monto:amountSchema,fecha:daySchema,motivo:textSchema.max(2000)}),
 async(data,client)=>operationMessage(await runOperation(client,'finance.retention-use',{...data,fecha:fechaOperacionMs(data.fecha)})),
 {name:'finance.retention-use',roles:['admin'],revalidate:routes});
