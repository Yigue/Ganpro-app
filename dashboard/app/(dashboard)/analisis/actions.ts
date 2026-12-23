'use server';
import {z} from 'zod';
import {crearAccion,fechaInicioMs,fechaVencimientoMs} from '@/lib/db/actions';
import {runOperation} from '@/lib/commands/rpc';
import {operationMessage} from '@/lib/commands/message';
const source=z.object({url:z.string().url().regex(/^https?:/),titulo:z.string().min(1).max(300)});
const schema=z.object({
 titulo:z.string().trim().min(1).max(200),pregunta:z.string().trim().min(1).max(3000),
 metodo:z.string().trim().min(1).max(3000),conclusion:z.string().max(5000).optional(),
 desde:z.string(),hasta:z.string(),lote_id:z.string().optional(),parent_id:z.string().optional(),
 corte:z.enum(['CONSERVAR','ACTUALIZAR']).default('ACTUALIZAR'),
 supuestos:z.string().max(30000).default('').transform(value=>({descripcion:value})),
 fuentes:z.string().max(10000).default('').transform((text,ctx)=>{
  const rows=text.trim()?text.trim().split('\n').map(line=>{const [url,...title]=line.split('|');return {url:url.trim(),titulo:title.join('|').trim()};}):[];
  const result=z.array(source).max(30).safeParse(rows);
  if(!result.success){ctx.addIssue({code:'custom',message:'Ingresá una fuente por línea con URL y título separados por |.'});return z.NEVER;}
  return result.data;
 }),
});
export const saveAnalysis=crearAccion(schema,async(data,client)=>operationMessage(await runOperation(client,'analysis.save',{
 ...data,desde:fechaInicioMs(data.desde),hasta:fechaVencimientoMs(data.hasta),
})),{name:'analysis.save',revalidate:['/analisis']});
