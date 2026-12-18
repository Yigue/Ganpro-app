import 'server-only';
import {cache} from 'react';
import {createClient} from '@/lib/supabase/server';
import {databaseError} from '@/lib/commands/errors';
import {managementSchema} from './schema';
export const emptyManagement = () => managementSchema.parse({insumos:[],partidas:[],consumos:[],ciclos:[],pastoreo:[],cierres:[],bancos:[],extractos:[],documentos:[]});
export const getManagement=cache(async(keys?: string[])=>{
 const client=await createClient();const result=keys ? await client.rpc('ganpro_management_sections',{p_keys:keys}) : await client.rpc('ganpro_management_snapshot');
 if(result.error)throw databaseError(result.error);
 if (keys && (!result.data || keys.some(key => !Array.isArray(result.data[key])))) throw databaseError({code:'INVALID_OUTPUT'});
 return managementSchema.parse({...emptyManagement(),...result.data});
});
