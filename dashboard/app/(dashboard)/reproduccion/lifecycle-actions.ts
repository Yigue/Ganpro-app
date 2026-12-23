'use server';
import {z} from 'zod';
import {acquiredPregnancySchema,birthSchema,offspringSchema,parentageSchema} from '@/lib/finance/reproduction-input';
import {crearAccion,fechaOperacionMs} from '@/lib/db/actions';
import {runOperation} from '@/lib/commands/rpc';
import {operationMessage} from '@/lib/commands/message';
const routes=['/','/stock','/reproduccion','/gestion','/mapa','/costos'];
export const registerAcquiredPregnancy=crearAccion(acquiredPregnancySchema,async(data,client)=>operationMessage(await runOperation(client,'repro.acquired',{
 ...data,fecha:fechaOperacionMs(data.fecha),
})),{name:'repro.acquired',revalidate:routes});
const input=birthSchema.omit({crias:true}).extend({crias:z.string().max(5000).transform((value,ctx)=>{
 try{return JSON.parse(value) as unknown;}catch{ctx.addIssue({code:'custom',message:'Revisá los datos de las crías.'});return z.NEVER;}
}).pipe(z.array(offspringSchema).min(1).max(3))});
export const registerBirth=crearAccion(input,async(data,client)=>operationMessage(await runOperation(client,'repro.birth',{
 ...data,fecha:fechaOperacionMs(data.fecha),
})),{name:'repro.birth',revalidate:routes});
export const saveParentage=crearAccion(parentageSchema,async(data,client)=>operationMessage(await runOperation(client,'repro.parentage',data)),
 {name:'repro.parentage',revalidate:routes});
