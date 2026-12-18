import {beforeEach,afterAll,it,expect} from 'vitest';
import {createHash,randomUUID} from 'node:crypto';
import {pool,fixture,command,ADMIN,FIELD,asRole} from './fixtures';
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
