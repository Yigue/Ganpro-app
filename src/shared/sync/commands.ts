import {useCommandQueue} from '@store/commandQueueStore';
import {z} from 'zod';

const receiptSchema=z.union([z.object({id:z.string().min(1)}).passthrough(),z.object({aplicaciones:z.array(z.object({id:z.string().min(1)}).passthrough()).min(1),cantidad:z.number().int().positive()}).passthrough()]);
const failureSchema=z.object({code:z.string().optional(),requestId:z.string().optional()});
/** A lost response retains the same receipt key for the next confirmation attempt. */
export async function sendPendingCommands(baseUrl:string):Promise<void>{
  if(!useCommandQueue.persist.hasHydrated())return;
  for(const command of useCommandQueue.getState().commands.filter(row=>row.status==='pending')){
    const response=await fetch(baseUrl+'/sync/command',{
      method:'POST',headers:{'Content-Type':'application/json'},
      body:JSON.stringify({name:command.name,key:command.key,data:command.data,device_id:command.deviceId}),
      signal:AbortSignal.timeout(30000),
    });
    const body:unknown=await response.json();
    if(response.ok){if(!receiptSchema.safeParse(body).success)throw new Error('La respuesta de confirmación requiere revisión.');useCommandQueue.getState().resolve(command.key,'confirmed','Confirmado por el servidor.',body);continue;}
    const failure=failureSchema.safeParse(body);
    const code=failure.success?failure.data.code:undefined;
    if(response.status===401||response.status===403)throw new Error('La autorización del dispositivo requiere revisión.');
    if(response.status===409||response.status===400||(code && code!=='SERVICE_UNAVAILABLE'&&code!=='SETUP_REQUIRED')){
      useCommandQueue.getState().resolve(command.key,'review','Revisá los datos y el estado del animal o insumo. Referencia '+(failure.success?failure.data.requestId??command.key:command.key));
      continue;
    }
    throw new Error('La confirmación sigue pendiente.');
  }
}
