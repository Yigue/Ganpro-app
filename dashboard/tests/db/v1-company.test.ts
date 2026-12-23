import {beforeEach,afterAll,it,expect} from 'vitest';
import {randomUUID,createHash} from 'node:crypto';
import {pool,fixture,command,ADMIN,FIELD,asRole} from './fixtures';
beforeEach(fixture);afterAll(()=>pool.end());
it('receives a loan, repays principal and interest, then reverses the repayment consistently',async()=>{
 const date=Date.now()-10000;
 const account=await command('finance.account',{nombre:'Banco',saldo_inicial:'0',fecha:date});
 const loan=await command('company.funding',{tipo:'PRESTAMO',monto:'200000',fecha:date,cuenta_id:account.id,acreedor:'Banco',motivo:'Capital de trabajo',vencimiento:date+86400000});
 await command('company.funding',{tipo:'CAPITAL',monto:'100000',interes:'5000',fecha:date+1,cuenta_id:account.id,financiamiento_id:loan.financiamiento_id,motivo:'Cuota'});
 const cash=await asRole(ADMIN,async client=>(await client.query('SELECT ganpro_treasury_snapshot() data')).rows[0].data);
 expect(cash.saldo).toBe('95000.00');
 expect(cash.documentos.find((doc:{categoria:string})=>doc.categoria==='CAPITAL').pendiente).toBe('100000.00');
 expect((await pool.query("SELECT monto FROM movimientos_financieros WHERE categoria='INTERESES'")).rows[0].monto).toBe(5000);
 expect((await pool.query('SELECT saldo FROM financiamientos')).rows[0].saldo).toBe('100000.00');
 const repayment=(await pool.query("SELECT id FROM movimientos_capital WHERE tipo='CAPITAL'")).rows[0].id;
 await command('company.reverse',{id:repayment,fecha:date+2,motivo:'Corrección de cuota'});
 expect((await pool.query('SELECT saldo FROM financiamientos')).rows[0].saldo).toBe('200000.00');
 const restored=await asRole(ADMIN,async client=>(await client.query('SELECT ganpro_treasury_snapshot() data')).rows[0].data);
 expect(restored.saldo).toBe('200000.00');
 expect((await pool.query("SELECT anulado_en FROM movimientos_financieros WHERE categoria='INTERESES'")).rows[0].anulado_en).not.toBeNull();
});
it('links a reusable counterparty without renaming historical documents',async()=>{
 const party=await command('counterparty.save',{nombre:'Proveedor A',contacto:'Contacto'});
 await expect(command('counterparty.save',{nombre:' proveedor a '})).rejects.toThrow('GANPRO_DUPLICATE_PARTY');
 await expect(command('counterparty.save',{id:'missing-party',nombre:'Otro'})).rejects.toThrow('GANPRO_NOT_FOUND');
 const doc=await command('finance.document',{tercero_id:party.id,tipo:'GASTO',categoria:'SANIDAD',monto:'100',fecha:Date.now()-10000});
 const version=(await pool.query('SELECT server_updated_at FROM terceros WHERE id=$1',[party.id])).rows[0].server_updated_at;
 await command('counterparty.save',{id:party.id,expected_version:version,nombre:'Proveedor B'});
 expect((await pool.query('SELECT contraparte,tercero_id FROM movimientos_financieros WHERE id=$1',[doc.id])).rows[0]).toEqual({contraparte:'Proveedor A',tercero_id:party.id});
});
it('a saved analysis retains its original stock and source data after later changes',async()=>{
 const date=Date.now()-10000;
 await command('stock.generic',{cantidad:2,sexo:'H',categoria:'Vaca',lote_id:'l1'});
 const data={titulo:'Vender o recriar',pregunta:'Qué conviene',metodo:'Escenario manual',supuestos:{precio:100},fuentes:[{url:'https://example.org/price',titulo:'Precio de referencia'}],desde:date-86400000,hasta:date+86400000};
 await expect(command('analysis.save',{...data,fuentes:[{titulo:'Sin URL'}]})).rejects.toThrow('GANPRO_INVALID_INPUT');
 const key=randomUUID();
 const saved=await command('analysis.save',data,key);
 await command('stock.generic',{cantidad:1,sexo:'H',categoria:'Vaca',lote_id:'l1'});
 expect(await command('analysis.save',data,key)).toEqual(saved);
 const snapshot=(await pool.query('SELECT snapshot,fuentes FROM investigaciones WHERE id=$1',[saved.id])).rows[0];
 expect(snapshot.snapshot.animals).toHaveLength(2);
 expect(snapshot.fuentes[0].titulo).toBe('Precio de referencia');
});
it('replaying an offline device command returns its receipt with an attributed actor',async()=>{
 const credentials=await asRole(ADMIN,async client=>(await client.query("SELECT ganpro_device_register($1,'Manga') data",[FIELD])).rows[0].data);
 const hash=createHash('sha256').update(credentials.token).digest('hex');
 const payload={name:'finance.document',key:randomUUID(),device_id:credentials.id,data:{tipo:'GASTO',categoria:'OTRO',monto:'12.50',fecha:Date.now()-1000,contraparte:'Proveedor'}};
 const send=()=>asRole(null,async client=>(await client.query("SELECT ganpro_device_exchange($1,'command',0,$2) data",[hash,JSON.stringify(payload)])).rows[0].data,'service_role');
 expect(await send()).toEqual(await send());
 expect((await pool.query("SELECT actor_id,device_id FROM command_audit WHERE table_name='movimientos_financieros' ORDER BY recorded_tick DESC LIMIT 1")).rows[0]).toEqual({actor_id:FIELD,device_id:credentials.id});
});

it('registers an existing asset with its declared policy while leaving cash unchanged',async()=>{
 const before=(await pool.query('SELECT count(*)::int n FROM asientos_caja')).rows[0].n;
 const result=await command('company.asset-open',{nombre:'Instalación',valor_origen:'1000',valor_residual:'100',vida_util_meses:12,primer_mes:'2027-01',notas:'Valor de apertura declarado'});
 expect(result.id).toBeTruthy();
 expect((await pool.query('SELECT count(*)::int n FROM asientos_caja')).rows[0].n).toBe(before);
 expect((await pool.query('SELECT vida_util_meses FROM activos_empresa')).rows[0].vida_util_meses).toBe(12);
});
