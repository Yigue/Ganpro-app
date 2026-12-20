'use server';
import {z} from 'zod';
import {movementCorrection,birthCorrection} from '@/lib/stock/corrections';
import {crearAccion,fechaOperacionMs} from '@/lib/db/actions';
import {runOperation} from '@/lib/commands/rpc';
import {operationMessage} from '@/lib/commands/message';
const routes=['/','/stock','/movimientos','/reproduccion','/gestion','/costos','/mapa'];
export const reversePhysicalMovement=crearAccion(movementCorrection,async(data,client)=>operationMessage(await runOperation(client,'stock.movement-reverse',{
 ...data,fecha:fechaOperacionMs(data.fecha),
})),{name:'stock.movement-reverse',roles:['admin'],revalidate:routes});
const schema=birthCorrection.omit({crias_version:true}).extend({crias_version:z.string().max(10000).transform((value,ctx)=>{
 try{return JSON.parse(value) as unknown;}catch{ctx.addIssue({code:'custom',message:'Actualizá la información de las crías.'});return z.NEVER;}
}).pipe(birthCorrection.shape.crias_version)});
export const reverseBirth=crearAccion(schema,async(data,client)=>operationMessage(await runOperation(client,'repro.birth-reverse',{
 ...data,fecha:fechaOperacionMs(data.fecha),
})),{name:'repro.birth-reverse',roles:['admin'],revalidate:routes});
