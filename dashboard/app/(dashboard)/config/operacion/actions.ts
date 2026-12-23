'use server';
import {z} from 'zod';
import {crearAccion} from '@/lib/db/actions';
import {runOperation} from '@/lib/commands/rpc';
import {operationMessage} from '@/lib/commands/message';
const schema=z.object({
 tipo:z.enum(['PESO','ALTA','SANIDAD','FINANZAS']),registro_id:z.string().min(1).max(200),
 responsable_id:z.string().uuid(),estado:z.enum(['ABIERTA','EN_REVISION','CONCILIADA']),
 expected_version:z.coerce.number().int().optional(),notas:z.string().trim().min(1).max(3000),
});
export const saveReview=crearAccion(schema,async(data,client)=>operationMessage(await runOperation(client,'operations.review',data)),
 {name:'operations.review',roles:['admin'],revalidate:['/config/operacion']});
