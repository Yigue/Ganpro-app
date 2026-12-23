'use server';
import {commandContext} from '@/lib/commands/context';
import {z} from 'zod';
import {headers} from 'next/headers';
import {crearAccion,check} from '@/lib/db/actions';
export const registerDevice=crearAccion(z.object({usuario_id:z.string().uuid(),nombre:z.string().trim().min(1).max(120)}),
 async(data,client)=>{
  const result=check(await client.rpc('ganpro_device_register',{p_user:data.usuario_id,p_name:data.nombre,p_key:commandContext.getStore()?.key}));
  const token=z.object({token:z.string().regex(/^[a-f0-9]{64}$/)}).parse(result).token;
  const requestHeaders=await headers();
  const host=requestHeaders.get('host')??'';
  const protocol=requestHeaders.get('x-forwarded-proto')==='http'?'http':'https';
  return 'Copiá esta URL en el teléfono: '+protocol+'://'+host+'/api/k/'+token;
 },{name:'config.device-register',roles:['admin'],revalidate:['/config']});
export const revokeDevice=crearAccion(z.object({id:z.string().uuid()}),async(data,client)=>{
 check(await client.rpc('ganpro_device_revoke',{p_id:data.id}));return 'Dispositivo revocado.';
},{name:'config.device-revoke',roles:['admin'],revalidate:['/config']});
