'use server';
import {z} from 'zod';
import {budgetInput,budgetSchema} from '@/lib/finance/budget';
import {crearAccion} from '@/lib/db/actions';
import {runOperation} from '@/lib/commands/rpc';
import {operationMessage} from '@/lib/commands/message';
const schema=budgetInput.omit({lineas:true}).extend({lineas:z.string().max(100000).transform((value,ctx)=>{
 try{return JSON.parse(value) as unknown;}catch{ctx.addIssue({code:'custom',message:'Revisá las líneas del presupuesto.'});return z.NEVER;}
}).pipe(budgetInput.shape.lineas)}).pipe(budgetSchema);
export const saveBudget=crearAccion(schema,async(data,client)=>{
 return operationMessage(await runOperation(client,'budget.save',data));
},{name:'budget.save',roles:['admin'],revalidate:['/finanzas/presupuesto']});
