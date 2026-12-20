const RECIPE_FULL_PULL_KEY = 'ganpro-recipes-v4-pull';
import type {Database} from '@nozbe/watermelondb';
import {synchronize} from '@nozbe/watermelondb/sync';
import {useCommandQueue} from '@store/commandQueueStore';
import {useServerState} from '@store/serverStateStore';
import {sendPendingCommands} from './commands';
import {syncResponseSchema} from './schema';
import {normalizeChanges} from './normalizeChanges';

/** Publish local identities before commands that reference them, then refresh confirmed totals. */
export async function synchronizeDevice(database:Database,baseUrl:string,isCurrent:()=>boolean):Promise<void>{
 const assertCurrent=()=>{if(!isCurrent())throw new Error('Device authorization changed during synchronization.');};
 const exchange=()=>synchronize({
  database,migrationsEnabledAtVersion:1,
  pullChanges:async({lastPulledAt,schemaVersion,migration})=>{
   assertCurrent();
   const repair = await database.adapter.getLocal(RECIPE_FULL_PULL_KEY) === 'pending';
   const params=new URLSearchParams({last_pulled_at:String(repair ? 0 : lastPulledAt??0),schema_version:String(schemaVersion),migration:migration?JSON.stringify(migration):'null'});
   const response=await fetch(`${baseUrl}/sync/pull?${params.toString()}`,{signal:AbortSignal.timeout(30000)});
   if(!response.ok)throw new Error(`Pull failed: ${response.status}`);
   const {changes,timestamp,ganpro}=syncResponseSchema.parse(await response.json());
   assertCurrent();
   useServerState.getState().accept(ganpro);
   return {changes,timestamp};
  },
  pushChanges:async({changes,lastPulledAt})=>{
   assertCurrent();
   const response=await fetch(`${baseUrl}/sync/push?last_pulled_at=${lastPulledAt}`,{
    method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(normalizeChanges(changes)),signal:AbortSignal.timeout(30000),
   });
   if(!response.ok)throw new Error(`Push failed: ${response.status}`);
  },
 });
 await exchange();
 assertCurrent();
 await database.adapter.setLocal(RECIPE_FULL_PULL_KEY, 'done');
 if(useCommandQueue.getState().commands.some(command=>command.status==='pending')){
  await sendPendingCommands(baseUrl);
  assertCurrent();
  await exchange();
 }
}
