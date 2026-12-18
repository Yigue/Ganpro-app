import {z} from 'zod';
import {create} from 'zustand';
import {persist, createJSONStorage} from 'zustand/middleware';
import AsyncStorage from '@react-native-async-storage/async-storage';

const supplySchema=z.array(z.object({id:z.string(),operationId:z.string().nullable(),unit:z.string()}));
const batchSchema=z.array(z.object({id:z.string(),supplyId:z.string(),name:z.string(),quantity:z.number(),expiresAt:z.number().nullable()}));
export interface FieldState {
  healthSupplies:z.infer<typeof supplySchema>;
  batches:z.infer<typeof batchSchema>;
  deviceId: string | null;
  role: 'admin' | 'campo' | null;
  asOf: number | null;
  withdrawals: {animalId: string; until: number}[];
  cash: string | null;
}
interface ServerState extends FieldState {accept: (value: unknown) => void}
function parseState(value: unknown): FieldState | null {
  if (!value || typeof value !== 'object') return null;
  const data = value as Record<string, unknown>;
  if (!Number.isSafeInteger(data.asOf) || !Array.isArray(data.withdrawals)) return null;
  const withdrawals = data.withdrawals.filter((item: unknown): item is FieldState['withdrawals'][number] => {
    if (!item || typeof item !== 'object') return false;
    const row = item as Record<string, unknown>;
    return typeof row.animalId === 'string' && typeof row.until === 'number' && Number.isFinite(row.until);
  });
  const treasury = data.treasury as Record<string, unknown> | null;
  return {
    healthSupplies:supplySchema.parse(data.healthSupplies??[]),
    batches:batchSchema.parse(data.batches??[]),
    deviceId: typeof data.deviceId === 'string' ? data.deviceId : null,
    role: data.role === 'admin' || data.role === 'campo' ? data.role : null,
    asOf: data.asOf as number, withdrawals,
    cash: typeof treasury?.saldo === 'string' ? treasury.saldo : null,
  };
}
export const useServerState = create<ServerState>()(persist(set => ({
  healthSupplies:[],batches:[],deviceId: null, role: null, asOf: null, withdrawals: [], cash: null,
  accept: value => { const data = parseState(value); if (data) set(data); },
}), {name: 'ganpro-confirmed-state', storage: createJSONStorage(() => AsyncStorage)}));
