import {beforeEach,afterAll,it,expect} from 'vitest';
import {randomUUID} from 'node:crypto';
import {pool,fixture,command,ADMIN,FIELD,ADVISOR,asRole,DATE} from './fixtures';
import {assetExpenses,assetResults} from '../../lib/calc/assets';
import {compareBudget} from '../../lib/finance/budget';
beforeEach(fixture);afterAll(()=>pool.end());
async function asset(){
 const party=await command('counterparty.save',{nombre:'Proveedor'});
 const result=await command('company.asset-purchase',{nombre:'Equipo',valor_origen:'1000',valor_residual:'100',
 vida_util_meses:12,primer_mes:'2026-10',fecha:DATE,vencimiento:DATE,tercero_id:party.id,comprobante:'FACT-1',notas:'Equipo incorporado'});
 return {id:result.id,documento_id:result.documento_id,party:party.id};
}
const version=async(id:unknown)=>(await pool.query('SELECT server_updated_at FROM activos_empresa WHERE id=$1',[id])).rows[0].server_updated_at;
it('capitalizes a purchase, records an obligation, revalues prospectively and reports only disposal gain',async()=>{
 const result=await asset();
 expect((await pool.query('SELECT monto,es_capital FROM movimientos_financieros WHERE id=$1',[result.documento_id])).rows[0]).toEqual({monto:1000,es_capital:true});
 expect((await pool.query('SELECT count(*)::int n FROM asientos_caja')).rows[0].n).toBe(0);
 await expect(command('finance.void',{id:result.documento_id,fecha:DATE,motivo:'Borrado directo'})).rejects.toThrow('GANPRO_ASSET_CORRECTION');
 await command('company.asset-revalue',{id:result.id,expected_version:await version(result.id),valor_origen:'1500',valor_residual:'300',vida_util_meses:12,primer_mes:'2026-11',notas:'Tasación documentada'});
 const disposal=await command('company.asset-dispose',{id:result.id,expected_version:await version(result.id),tipo:'VENTA',monto:'1600',fecha:Date.parse('2026-12-15T12:00:00-03:00'),vencimiento:Date.parse('2026-12-15T12:00:00-03:00'),tercero_id:result.party,comprobante:'VENTA-1',notas:'Renovación'});
 const events=(await pool.query('SELECT * FROM activo_eventos')).rows,assets=(await pool.query('SELECT * FROM activos_empresa')).rows;
 expect(events.find(event=>event.id===disposal.id)).toMatchObject({valor_libro:'1400.00',resultado:'200.00'});
 expect(assetExpenses(assets,Date.now(),events).reduce((sum,row)=>sum+row.monto,0)).toBe(175);
 expect(assetResults(events,Date.now()).map(row=>row.monto)).toEqual([200]);
 const currentVersion=await version(result.id);
 await command('company.asset-reverse',{id:disposal.id,expected_version:currentVersion,fecha:Date.now(),motivo:'Corrección respaldada'});
 expect((await pool.query('SELECT anulado_en FROM movimientos_financieros WHERE categoria=$1',['VENTA_ACTIVO'])).rows[0].anulado_en).not.toBeNull();
 expect(assetResults((await pool.query('SELECT * FROM activo_eventos')).rows,Date.now())).toHaveLength(0);
});
it('rejects stale asset edits and rolls back the asset when the purchase obligation is invalid',async()=>{
 const result=await asset(),expected=await version(result.id);
 const data={id:result.id,expected_version:expected,valor_origen:'1500',valor_residual:'300',vida_util_meses:12,primer_mes:'2026-11',notas:'Tasación'};
 await command('company.asset-revalue',data);
 await expect(command('company.asset-revalue',data)).rejects.toThrow('GANPRO_CONFLICT');
 const count=(await pool.query('SELECT count(*)::int n FROM activos_empresa')).rows[0].n;
 await expect(command('company.asset-purchase',{nombre:'Otro',valor_origen:'1000',valor_residual:'100',vida_util_meses:12,primer_mes:'2026-10',fecha:DATE,vencimiento:DATE,tercero_id:'missing',comprobante:'X',notas:'Fuente'})).rejects.toThrow('GANPRO_INVALID_REFERENCE');
 expect((await pool.query('SELECT count(*)::int n FROM activos_empresa')).rows[0].n).toBe(count);
 await expect(command('company.asset-revalue',data,randomUUID(),FIELD)).rejects.toThrow('GANPRO_FORBIDDEN');
});
it('versions a budget without posting cash and rejects duplicate economic buckets or concurrent revisions',async()=>{
 const data={titulo:'Recría',notas:'Precios declarados',lote_id:'l1',lineas:[{mes:'2026-10',tipo:'INGRESO',categoria:'VENTA',unidad:'KG',cantidad:'100',precio:'10'}]};
 const first=await command('budget.save',data);
 await expect(command('budget.save',{...data,lineas:[...data.lineas,...data.lineas]})).rejects.toThrow('GANPRO_INVALID_INPUT');
 const revisions=await Promise.allSettled([command('budget.save',{...data,parent_id:first.id}),command('budget.save',{...data,parent_id:first.id})]);
 expect(revisions.filter(result=>result.status==='fulfilled')).toHaveLength(1);
 const budget=(await pool.query('SELECT * FROM presupuestos_empresa WHERE id=$1',[first.id])).rows[0];
 expect(budget.lineas[0].monto).toBe('1000.00');
 expect(compareBudget(budget,[]).lines[0]).toMatchObject({actual:0,variance:-1000,quantity:null,volume:null,price:null});
 expect((await pool.query('SELECT count(*)::int n FROM asientos_caja')).rows[0].n).toBe(0);
 await expect(command('budget.save',data,randomUUID(),FIELD)).rejects.toThrow('GANPRO_FORBIDDEN');
});
it('revises a conclusion with its original snapshot and blocks competing descendants',async()=>{
 const data={titulo:'Pregunta',pregunta:'Qué cambió',metodo:'Comparación',desde:DATE,hasta:DATE+86400000,supuestos:{},fuentes:[]};
 const first=await command('analysis.save',data);
 await command('stock.generic',{cantidad:2,sexo:'H',categoria:'Vaca'});
 const next=await command('analysis.save',{...data,parent_id:first.id,corte:'CONSERVAR',conclusion:'Nuevo criterio'});
 const rows=(await pool.query('SELECT id,snapshot FROM investigaciones')).rows;
 expect(rows.find(row=>row.id===next.id).snapshot).toEqual(rows.find(row=>row.id===first.id).snapshot);
 await expect(command('analysis.save',{...data,parent_id:first.id})).rejects.toThrow('GANPRO_CONFLICT');
 await expect(command('analysis.save',{...data,parent_id:'missing'})).rejects.toThrow('GANPRO_NOT_FOUND');
});
it('paginates real discrepancies, excludes credentials and prevents closing an unresolved review',async()=>{
 await pool.query("INSERT INTO animals(id,id_caravana,sexo,categoria) VALUES('old','OLD','H','Vaca')");
 await pool.query("INSERT INTO eventos(id,animal_id,tipo,timestamp,valor) VALUES('old-weight','old','PESO_ORIGEN_PENDIENTE',$1,250)",[DATE]);
 const status=await asRole(ADMIN,async client=>(await client.query("SELECT ganpro_operations_status('PESO','',1) data")).rows[0].data);
 expect(status.totales.PESO).toBe(1);expect(status.filas).toHaveLength(1);
 const data={tipo:'PESO',registro_id:'old-weight',responsable_id:ADMIN,estado:'EN_REVISION',notas:'Buscar planilla'};
 const review=await command('operations.review',data);
 const oldVersion=(await pool.query('SELECT version FROM revisiones_operativas WHERE id=$1',[review.id])).rows[0].version;
 await expect(command('operations.review',{...data,estado:'CONCILIADA',expected_version:oldVersion})).rejects.toThrow('GANPRO_PENDING_RECONCILIATION');
 await command('stock.weight-review',{id:'old-weight',expected_version:status.filas[0].expected_version,origen:'COLECTIVO',motivo:'Planilla original'});
 await command('operations.review',{...data,estado:'CONCILIADA',expected_version:oldVersion});
 await expect(asRole(ADVISOR,client=>client.query('SELECT ganpro_operations_status()'))).rejects.toThrow('GANPRO_FORBIDDEN');
});

it('cancels a mistaken acquisition through its asset without deleting the obligation history',async()=>{
 const result=await asset();
 await command('company.asset-cancel',{id:result.id,expected_version:await version(result.id),fecha:DATE+1,motivo:'Carga duplicada respaldada'});
 expect((await pool.query('SELECT anulado_en FROM activos_empresa WHERE id=$1',[result.id])).rows[0].anulado_en).not.toBeNull();
 expect((await pool.query('SELECT anulado_en FROM movimientos_financieros WHERE id=$1',[result.documento_id])).rows[0].anulado_en).not.toBeNull();
 expect((await pool.query('SELECT count(*)::int n FROM asientos_caja')).rows[0].n).toBe(0);
});
