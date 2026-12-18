import {InputError} from '@/lib/commands/errors';
export class SyncBodyTooLarge extends InputError {}
export async function readSyncBody(request:Request,limit=4000000):Promise<Record<string,unknown>>{
 if(Number(request.headers.get('content-length'))>limit)throw new SyncBodyTooLarge();
 const reader=request.body?.getReader();
 if(!reader)throw new InputError();
 const decoder=new TextDecoder();
 let bytes=0,text='';
 for(;;){
  const part=await reader.read();
  if(part.done)break;
  bytes+=part.value.byteLength;
  if(bytes>limit){await reader.cancel();throw new SyncBodyTooLarge();}
  text+=decoder.decode(part.value,{stream:true});
 }
 text+=decoder.decode();
 let value:unknown;
 try{value=JSON.parse(text);}catch{throw new InputError();}
 if(!value||typeof value!=='object'||Array.isArray(value))throw new InputError();
 return value as Record<string,unknown>;
}
