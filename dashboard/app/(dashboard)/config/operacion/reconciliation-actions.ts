'use server';
import {z} from 'zod';
import {historicalReview,openingReview,recipientsReview} from '@/lib/operations/reconciliation-input';
import {crearAccion,fechaOperacionMs} from '@/lib/db/actions';
import {runOperation} from '@/lib/commands/rpc';
import {operationMessage} from '@/lib/commands/message';
const routes=['/','/config/operacion','/stock','/movimientos','/sanidad','/costos','/mapa'];
export const reviewOpening=crearAccion(openingReview,async(data,client)=>operationMessage(await runOperation(client,'stock.opening-review',{
 ...data,fecha:fechaOperacionMs(data.fecha),
})),{name:'stock.opening-review',roles:['admin'],revalidate:routes});
export const discardInvalidWeight=crearAccion(historicalReview,async(data,client)=>operationMessage(await runOperation(client,'stock.weight-discard',data)),
 {name:'stock.weight-discard',roles:['admin'],revalidate:routes});
const schema=recipientsReview.omit({animal_ids:true}).extend({animal_ids:z.string().max(100000).transform((value,ctx)=>{
 try{return JSON.parse(value) as unknown;}catch{ctx.addIssue({code:'custom',message:'Revisá los animales seleccionados.'});return z.NEVER;}
}).pipe(recipientsReview.shape.animal_ids)});
export const reviewRecipients=crearAccion(schema,async(data,client)=>operationMessage(await runOperation(client,'health.recipients-review',data)),
 {name:'health.recipients-review',roles:['admin'],revalidate:routes});
