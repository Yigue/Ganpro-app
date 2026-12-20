import {beforeEach,afterAll,it,expect} from 'vitest';
import {randomUUID} from 'node:crypto';
import {pool,fixture,command,snapshot,entry,FIELD,ADVISOR,asRole} from './fixtures';
import {ledgerSchema} from '../../lib/db/ledger-types';
beforeEach(fixture);afterAll(()=>pool.end());
const date=Date.parse('2026-10-02T12:00:00-03:00');
async function sale(){
 await entry(['LQ-1']);
 return command('stock.movement',{tipo:'VENTA',animal_ids:[(await pool.query("SELECT id FROM animals WHERE id_caravana='LQ-1'")).rows[0].id],
 fecha:date,kg:300,monto:'1000',contraparte:'Consignatario'});
}
const items=[{tipo:'COSTO',categoria:'COMISION',monto:'100',concepto:'Comisión',comprobante:'LIQ-001'},
 {tipo:'RETENCION',categoria:'IMPUESTOS',monto:'50',concepto:'Retención recuperable',comprobante:'CERT-001'}];
it('liquidates gross sale, expense and tax credit without manufacturing cash or duplicating costs',async()=>{
 const doc=await sale(),key=randomUUID();
 const data={movimiento_id:doc.id,fecha:date+1,motivo:'Liquidación autorizada',items};
 const result=await command('finance.liquidate',data,key);
 expect(await command('finance.liquidate',data,key)).toEqual(result);
 const account=await command('finance.account',{nombre:'Banco',saldo_inicial:'0',fecha:date});
 await command('finance.settle',{movimiento_id:doc.id,cuenta_id:account.id,monto:'850',fecha:date+2});
 ledgerSchema.parse(await snapshot());
 const ledger=await snapshot() as {totales:{saldo:string};documentos:{id:string;pendiente:string;compensado:string;pagado_caja:string}[]};
 expect(ledger.totales.saldo).toBe('850.00');
 expect(ledger.documentos.find(d=>d.id===doc.id)).toMatchObject({pendiente:'0.00',compensado:'150.00',pagado_caja:'850.00'});
 expect((await pool.query("SELECT count(*)::int n FROM movimientos_financieros WHERE categoria='COMISION'")).rows[0].n).toBe(1);
 expect((await pool.query("SELECT count(*)::int n FROM movimientos_financieros WHERE categoria='IMPUESTOS'")).rows[0].n).toBe(0);
 await expect(command('finance.settle',{movimiento_id:doc.id,cuenta_id:account.id,monto:'1',fecha:date+3})).rejects.toThrow('GANPRO_INSUFFICIENT_BALANCE');
});
it('rolls back every deduction and expense when a later item exceeds the sale balance',async()=>{
 const doc=await sale();
 await expect(command('finance.liquidate',{movimiento_id:doc.id,fecha:date+1,motivo:'Prueba',items:[items[0],{...items[1],monto:'950'}]})).rejects.toThrow('GANPRO_INSUFFICIENT_BALANCE');
 expect((await pool.query('SELECT count(*)::int n FROM compensaciones_documentos')).rows[0].n).toBe(0);
 expect((await pool.query("SELECT count(*)::int n FROM movimientos_financieros WHERE categoria='COMISION'")).rows[0].n).toBe(0);
});
it('reverses a compensation in a later month preserving historical balances and reopening both documents',async()=>{
 const doc=await sale();
 await command('finance.liquidate',{movimiento_id:doc.id,fecha:date+1,motivo:'Autorización',items:[items[0]]});
 const offset=(await pool.query('SELECT id FROM compensaciones_documentos')).rows[0].id;
 await command('finance.offset-reverse',{id:offset,fecha:Date.parse('2026-11-01T12:00:00-03:00'),motivo:'Liquidación corregida'});
 const old=await snapshot() as {documentos:{id:string;pendiente:string}[]};
 const current=await snapshot('2026-11') as {documentos:{id:string;pendiente:string}[]};
 expect(old.documentos.find(d=>d.id===doc.id)?.pendiente).toBe('900.00');
 expect(current.documentos.find(d=>d.id===doc.id)?.pendiente).toBe('1000.00');
 expect((await pool.query('SELECT count(*)::int n FROM asientos_caja')).rows[0].n).toBe(0);
 await expect(command('finance.offset-reverse',{id:offset,fecha:Date.now(),motivo:'Otra vez'})).rejects.toThrow('GANPRO_ALREADY_REVERSED');
});
it('serializes competing deductions and refuses field/advisor or anonymous writes',async()=>{
 const doc=await sale();
 const data={movimiento_id:doc.id,fecha:date+1,motivo:'Autorización',items:[{...items[0],monto:'600'}]};
 const results=await Promise.allSettled([command('finance.liquidate',data),command('finance.liquidate',data)]);
 expect(results.filter(r=>r.status==='fulfilled')).toHaveLength(1);
 for(const actor of [FIELD,ADVISOR])await expect(command('finance.liquidate',data,randomUUID(),actor)).rejects.toThrow('GANPRO_FORBIDDEN');
 await expect(asRole(null,client=>client.query('SELECT * FROM compensaciones_documentos'),'anon')).rejects.toThrow();
});
it('applies a retained tax credit once without reducing the sale twice or producing cash',async()=>{
 const doc=await sale();await command('finance.liquidate',{movimiento_id:doc.id,fecha:date+1,motivo:'Certificado',items:[items[1]]});
 const credit=(await pool.query("SELECT id FROM compensaciones_documentos WHERE tipo='RETENCION'")).rows[0].id;
 const tax=await command('finance.document',{tipo:'GASTO',categoria:'IMPUESTOS',monto:'80',fecha:date+1,descripcion:'Obligación fiscal'});
 const applied=await command('finance.retention-use',{retencion_id:credit,gasto_id:tax.id,monto:'50',fecha:date+2,motivo:'Aplicación de certificado'});
 const ledger=ledgerSchema.parse(await snapshot());
 expect(ledger.documentos.find(row=>row.id===doc.id)?.pendiente).toBe('950.00');
 expect(ledger.documentos.find(row=>row.id===tax.id)?.pendiente).toBe('30.00');
 expect(ledger.totales.saldo).toBe('0');
 await expect(command('finance.retention-use',{retencion_id:credit,gasto_id:tax.id,monto:'1',fecha:date+3,motivo:'Exceso'})).rejects.toThrow('GANPRO_INSUFFICIENT_BALANCE');
 await expect(command('finance.offset-reverse',{id:credit,fecha:date+3,motivo:'Reversión fuera de orden'})).rejects.toThrow('GANPRO_REVERSAL_REQUIRED');
 await command('finance.offset-reverse',{id:applied.id,fecha:date+3,motivo:'Reversión de aplicación'});
 await command('finance.offset-reverse',{id:credit,fecha:date+4,motivo:'Reversión del certificado'});
 expect((await pool.query('SELECT count(*)::int n FROM asientos_caja')).rows[0].n).toBe(0);
});
