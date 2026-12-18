import 'server-only';
import {createClient} from '@/lib/supabase/server';
import {databaseError} from '@/lib/commands/errors';
import {ledgerSchema,monthSchema} from './ledger-types';
export async function getLedger(month:string){
 const client=await createClient();
 const result=await client.rpc('ganpro_ledger_snapshot',{p_month:monthSchema.parse(month)});
 if(result.error)throw databaseError(result.error);
 return ledgerSchema.parse(result.data);
}

/** Used only by views that do not render or consume a financial snapshot. */
export function unusedLedger(month:string){
 return ledgerSchema.parse({mes:month,cuentas:[],documentos:[],asientos:[],totales:{saldo:'0',por_cobrar:'0',por_pagar:'0',cobros_vencidos:'0',pagos_vencidos:'0',cobros:'0',pagos:'0',flujo:'0'},anteriores:{cantidad:0,monto:'0',filas:[]}});
}
