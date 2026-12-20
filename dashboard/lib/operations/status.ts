import 'server-only';
import {z} from 'zod';
import {createClient} from '@/lib/supabase/server';
import {databaseError,DataError,DomainError} from '@/lib/commands/errors';
export const reviewKind=z.enum(['PESO','ALTA','SANIDAD','FINANZAS']);
export const reviewSchema=z.object({
 id:z.string(),tipo:reviewKind,registro_id:z.string(),responsable_id:z.string().uuid(),
 estado:z.enum(['ABIERTA','EN_REVISION','CONCILIADA']),notas:z.string(),version:z.number(),
});
const schema=z.object({
 version:z.number().int().min(95),fecha:z.number(),tipo:reviewKind,totales:z.record(z.string(),z.number()),
 filas:z.array(z.object({id:z.string(),tipo:reviewKind,animal_id:z.string().nullable(),identificacion:z.string().nullable(),fecha:z.number(),detalle:z.string(),expected_version:z.number()})),
 recibos:z.array(z.object({id:z.string().uuid(),command:z.string(),actor_id:z.string().uuid(),created_at:z.string()})),
 dispositivos:z.array(z.object({id:z.string().uuid(),nombre:z.string(),usuario_id:z.string().uuid(),revocado_en:z.number().nullable(),ultimo_intercambio:z.number().nullable(),ultima_accion:z.string().nullable()})),
 revisiones:z.array(reviewSchema),
});
export type OperationsStatus=z.infer<typeof schema>;
export async function getOperationsStatus(kind:z.infer<typeof reviewKind>,after:string){
 const client=await createClient();
 const result=await client.rpc('ganpro_operations_status',{p_kind:kind,p_after:after,p_limit:50});
 if(result.error?.code==='PGRST202')throw new DomainError('SETUP_REQUIRED');
 if(result.error)throw databaseError(result.error);
 const parsed=schema.safeParse(result.data);if(!parsed.success)throw new DataError('INVALID_OUTPUT');
 return parsed.data;
}
