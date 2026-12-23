import {beforeEach,afterAll,it,expect} from 'vitest';
import {createHash,randomUUID} from 'node:crypto';
import {pool,fixture,command,ADMIN,FIELD,asRole,entry} from './fixtures';
beforeEach(fixture);afterAll(()=>pool.end());
it('confirms the full treatment group once and keeps withdrawal after a move',async()=>{
 await command('stock.generic',{cantidad:2,sexo:'H',categoria:'Vaca',lote_id:'l1',potrero_id:'p1'});
 await pool.query("INSERT INTO operations_catalog(id,nombre,tipo,dias_carencia) VALUES('vaccine','Producto','TRATAMIENTO',10)");
 const ids=(await pool.query('SELECT id FROM animals ORDER BY id')).rows.map(row=>row.id);
 const key=randomUUID(),data={animal_ids:ids,operation_id:'vaccine',fecha:Date.now(),dosis:5,notas:'Aplicación de prueba'};
 expect(await command('health.apply-many',data,key)).toEqual(await command('health.apply-many',data,key));
 expect((await pool.query('SELECT count(*)::int n FROM operation_logs')).rows[0].n).toBe(2);
 expect((await pool.query('SELECT count(*)::int n FROM aplicacion_animales')).rows[0].n).toBe(2);
 expect((await pool.query('SELECT notas FROM operation_logs LIMIT 1')).rows[0].notas).toBe('Aplicación de prueba');
 await command('stock.movement',{tipo:'TRASLADO',fecha:Date.now(),animal_ids:[ids[0]],potrero_destino_id:'p2'});
 const device=await asRole(ADMIN,async client=>(await client.query("SELECT ganpro_device_register($1,'Teléfono') data",[FIELD])).rows[0].data);
 const hash=createHash('sha256').update(device.token).digest('hex');
 const pull=await asRole(null,async client=>(await client.query("SELECT ganpro_device_exchange($1,'pull') data",[hash])).rows[0].data,'service_role');
 expect(pull.ganpro.withdrawals.map((row:{animalId:string})=>row.animalId).sort()).toEqual(ids.sort());
});
it('syncs the native v3 empty-pregnancy observation once without culling or inventing a reproductive cycle', async () => {
 await entry(['MOTHER'], {sexo:'H', categoria:'Vaca', kg:300});
 const original = (await pool.query('SELECT * FROM animals')).rows[0];
 const device = await asRole(ADMIN, async client => (await client.query("SELECT ganpro_device_register($1,'Tablet de ensayo') data",[FIELD])).rows[0].data);
 const hash = createHash('sha256').update(device.token).digest('hex');
 const exchange = (action: string, since = 0, changes: unknown = {}) => asRole(null, async client =>
  (await client.query('SELECT ganpro_device_exchange($1,$2,$3,$4) data',[hash,action,since,JSON.stringify(changes)])).rows[0].data,'service_role');
 const before = await exchange('pull');
 const id = randomUUID(), timestamp = Date.now();
 const changes = {eventos:{created:[{id, animal_id:original.id, tipo:'TACTO', valor:null, notas:'tacto:vacia',
  lote_destino_id:null, timestamp, created_at:timestamp, updated_at:timestamp}], updated:[], deleted:[]}};
 await exchange('push', before.timestamp, changes);
 await exchange('push', before.timestamp, changes);
 expect((await pool.query('SELECT * FROM animals')).rows[0]).toEqual(original);
 expect((await pool.query('SELECT count(*)::int n FROM repro_ciclos')).rows[0].n).toBe(0);
 expect((await pool.query('SELECT count(*)::int n FROM eventos WHERE id=$1',[id])).rows[0].n).toBe(1);
 const after = await exchange('pull', before.timestamp);
 expect(after.changes.eventos.created).toEqual(expect.arrayContaining([expect.objectContaining({id, notas:'tacto:vacia'})]));
});
async function connectTestDevice() {
 const device = await asRole(ADMIN, async client => (await client.query("SELECT ganpro_device_register($1,'Tablet de ensayo') data",[FIELD])).rows[0].data);
 const hash = createHash('sha256').update(device.token).digest('hex');
 return (action: string, changes: unknown = {}) => asRole(null, async client =>
  (await client.query('SELECT ganpro_device_exchange($1,$2,0,$3) data',[hash,action,JSON.stringify(changes)])).rows[0].data,'service_role');
}
it('confirms the native medication quantity, batch cost and withdrawal together under one device receipt', async () => {
 await entry(['TREATED']);
 const animalId = (await pool.query('SELECT id FROM animals')).rows[0].id;
 await pool.query("INSERT INTO operations_catalog(id,nombre,tipo,dias_carencia,costo_unitario) VALUES('drug','Producto','TRATAMIENTO',10,999)");
 const now = Date.now();
 const supply = await command('supply.open',{nombre:'Producto',tipo:'MEDICAMENTO',unidad:'ML',operation_id:'drug',cantidad:10,valor_inicial:'100',fecha:now,partida:'D1',caducidad:now+86400000});
 const batchId = (await pool.query('SELECT id FROM insumo_partidas')).rows[0].id;
 const exchange = await connectTestDevice();
 const state = await exchange('pull');
 const data = {key:randomUUID(),device_id:state.ganpro.deviceId,name:'health.apply',data:{animal_id:animalId,alcance:'animal',
  operation_id:'drug',fecha:now,dosis:2.5,responsable:'Operador de ensayo',insumo_id:supply.id,partida_id:batchId,notas:'2,5 ml declarados'}};
 expect(await exchange('command',data)).toEqual(await exchange('command',data));
 const application = (await pool.query('SELECT animal_id,dosis,costo_total,fecha_fin_carencia FROM operation_logs')).rows[0];
 expect(application).toMatchObject({animal_id:animalId,dosis:2.5,costo_total:'25.00'});
 expect(Number(application.fecha_fin_carencia)).toBe(now+10*86400000);
 expect((await pool.query('SELECT cantidad,valor FROM insumos_campo')).rows[0]).toEqual({cantidad:'7.5000',valor:'75.00'});
 expect(Number((await pool.query('SELECT cantidad FROM insumo_partidas')).rows[0].cantidad)).toBe(7.5);
 expect((await pool.query('SELECT count(*)::int n FROM aplicacion_animales')).rows[0].n).toBe(1);
 expect((await pool.query('SELECT count(*)::int n FROM asientos_caja')).rows[0].n).toBe(0);
});
it('preserves an unspecified native procedure dose as unknown rather than inventing one unit', async () => {
 await entry(['CHECKED']);
 const animalId = (await pool.query('SELECT id FROM animals')).rows[0].id;
 await pool.query("INSERT INTO operations_catalog(id,nombre,tipo,dias_carencia) VALUES('exam','Revisión','TRATAMIENTO',0)");
 const exchange = await connectTestDevice();
 const state = await exchange('pull');
 await exchange('command',{key:randomUUID(),device_id:state.ganpro.deviceId,name:'health.apply',data:{animal_id:animalId,
  alcance:'animal',operation_id:'exam',fecha:Date.now(),dosis:null,responsable:'',insumo_id:null,partida_id:null,notas:''}});
 expect((await pool.query('SELECT dosis FROM operation_logs')).rows[0].dosis).toBeNull();
 expect((await pool.query('SELECT count(*)::int n FROM insumo_movimientos')).rows[0].n).toBe(0);
});
