import type { ServerClient } from '@/lib/supabase/server';
import { commandContext } from './context';
import {assertOperationSchema} from './schema-check';
import {z} from 'zod';
import { databaseError,DomainError,DataError } from './errors';
/** Native PostgreSQL transaction; no service role for user operations. */
export async function runOperation(client: ServerClient, name: string, data: unknown) {
  const key = commandContext.getStore()?.key;
  if (!key) throw new Error('Command context required');
  await assertOperationSchema(name,async(table,columns)=>{const {error}=await client.from(table).select(columns).limit(0);return {error};});
  if (['stock.movement-reverse','repro.birth-reverse'].includes(name)) {
    const status=await client.rpc('ganpro_v1_capabilities');
    if(status.error?.code==='PGRST202')throw new DomainError('SETUP_REQUIRED');
    if(status.error)throw databaseError(status.error);
    if(!z.object({version:z.number().min(96),physical_corrections:z.literal(true)}).safeParse(status.data).success)throw new DomainError('SETUP_REQUIRED');
  }
  if (['company.asset-cancel','stock.opening-review','stock.weight-discard','health.recipients-review','finance.retention-use','operations.review','repro.acquired','repro.birth','repro.parentage','company.asset-purchase','company.asset-revalue','company.asset-dispose','company.asset-reverse','budget.save','finance.offset','finance.liquidate','finance.offset-reverse'].includes(name)) {
    const status=await client.rpc('ganpro_v1_capabilities');
    if(status.error?.code==='PGRST202')throw new DomainError('SETUP_REQUIRED');
    if(status.error)throw databaseError(status.error);
    if(!z.object({version:z.number().min(95),liquidations:z.literal(true)}).safeParse(status.data).success)throw new DomainError('SETUP_REQUIRED');
  }
  if (name.startsWith('company.') || name === 'counterparty.save' || name === 'analysis.save' || name === 'stock.weight-review') {
    const status = await client.rpc('ganpro_v1_capabilities');
    if (status.error?.code === 'PGRST202') throw new DomainError('SETUP_REQUIRED');
    if (status.error) throw databaseError(status.error);
    if (!z.object({version:z.number().min(82)}).safeParse(status.data).success) throw new DomainError('SETUP_REQUIRED');
  }
  if(['stock.generic','stock.readings','stock.save','stock.movement','stock.lot-save','finance.settle'].includes(name)){
    const status=await client.rpc('ganpro_stock_capabilities');
    if(status.error){if(status.error.code==='PGRST202')throw new DomainError('SETUP_REQUIRED');throw databaseError(status.error);}
    const parsed=z.object({version:z.number().int(),intake:z.boolean(),movement:z.boolean(),lots:z.boolean()}).safeParse(status.data);
    if(!parsed.success)throw new DataError('INVALID_OUTPUT');
    if(parsed.data.version<60||!parsed.data.intake||!parsed.data.movement||!parsed.data.lots)throw new DomainError('SETUP_REQUIRED');
  }
  if(['repro.service','config.paddock'].includes(name)){
    const status=await client.rpc('ganpro_analysis_capabilities');
    if(status.error){if(status.error.code==='PGRST202')throw new DomainError('SETUP_REQUIRED');throw databaseError(status.error);}
    const parsed=z.object({version:z.number(),service:z.boolean(),paddock:z.boolean(),treasury:z.boolean()}).safeParse(status.data);
    if(!parsed.success)throw new DataError('INVALID_OUTPUT');
    if(parsed.data.version<62||!parsed.data.service||!parsed.data.paddock||!parsed.data.treasury)throw new DomainError('SETUP_REQUIRED');
  }
  const result = await client.rpc('ganpro_command', { p_name: name, p_key: key, p_data: data });
  if (result.error) throw databaseError(result.error);
  const summary = z.object({id:z.string().max(200).optional()}).passthrough().safeParse(result.data);
  const context = commandContext.getStore();
  if (context && summary.success) context.recordId = summary.data.id;
  return result.data as unknown;
}
