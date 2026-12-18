import {beforeEach,afterAll,it,expect} from 'vitest';
import {createHash,randomUUID} from 'node:crypto';
import {pool,fixture,command,ADMIN,FIELD,ADVISOR,asRole} from './fixtures';
beforeEach(fixture);
afterAll(()=>pool.end());
it('keeps collective purchase weights outside individual gain and validates genuine weights',async()=>{
 const date=Date.now()-10000;
 await command('stock.movement',{tipo:'COMPRA',fecha:date,caravanas:['ONE','TWO'],sexo:'M',categoria:'Novillo',kg:600,monto:'60000'});
 const rows=await pool.query("SELECT tipo,origen_peso,valor FROM eventos WHERE valor IS NOT NULL ORDER BY id");
 expect(rows.rows).toHaveLength(2);
 expect(rows.rows.every(row=>row.tipo==='PESO_ESTIMADO'&&row.origen_peso==='COLECTIVO'&&row.valor===300)).toBe(true);
 const animal=(await pool.query("SELECT id FROM animals LIMIT 1")).rows[0].id;
 await expect(pool.query("INSERT INTO eventos(animal_id,tipo,valor,timestamp) VALUES($1,'PESAJE',NULL,$2)",[animal,date])).rejects.toThrow('GANPRO_INVALID_INPUT');
});
it('reversing a sale captured before the previous cut produces zero physical growth',async()=>{
 const now=Date.now()-1000,yesterday=now-86400000;
 await pool.query("INSERT INTO animals(id,id_caravana,sexo,categoria,peso_actual,created_at) VALUES('probe','PROBE','M','Novillo',300,$1)",[yesterday-86400000]);
 const sale=await command('stock.movement',{tipo:'VENTA',fecha:yesterday-100,caravanas:['PROBE'],kg:300,monto:'30000'});
 await pool.query("INSERT INTO inventario_cierres(fecha,receipt_tick,cabezas,kg,valor_animales,valor_insumos,animales,insumos,actor_id) VALUES($1,ganpro_next_sync_ms(),0,0,0,0,'[]','[]',$2)",[yesterday,ADMIN]);
 await command('finance.void',{id:sale.id,fecha:now,motivo:'Corrección'});
 await command('inventory.close',{fecha:now,precios:{Novillo:'100'}});
 const result=(await pool.query("SELECT resultado FROM inventario_cierres ORDER BY fecha DESC LIMIT 1")).rows[0].resultado;
 expect(Number(result.produccion_kg)).toBe(0);
 expect(Number(result.margen)).toBe(0);
});
it('new accounts are pending and cannot read stock until explicitly authorized',async()=>{
 const id='20000000-0000-4000-8000-000000000001';
 await pool.query("INSERT INTO auth.users(id,email) VALUES($1,'pending@test.invalid')",[id]);
 const profile=(await pool.query('SELECT aprobado,rol FROM perfiles WHERE id=$1',[id])).rows[0];
 expect(profile).toEqual({aprobado:false,rol:'asesor'});
 expect(await asRole(id,async client=>(await client.query('SELECT * FROM animals')).rowCount)).toBe(0);
 await expect(command('stock.generic',{cantidad:1,sexo:'H',categoria:'Vaca'},undefined,id)).rejects.toThrow('GANPRO_FORBIDDEN');
});
it('device credentials identify the operator, expose fixed withdrawal and can be individually revoked',async()=>{
 const device=await asRole(ADMIN,async client=>(await client.query("SELECT ganpro_device_register($1,'Teléfono de campo') data",[FIELD])).rows[0].data);
 const hash=createHash('sha256').update(device.token).digest('hex');
 const pull=await asRole(null,async client=>(await client.query("SELECT ganpro_device_exchange($1,'pull') data",[hash])).rows[0].data,'service_role');
 expect(pull.ganpro.role).toBe('campo');expect(pull.ganpro.treasury).toBeNull();
 await asRole(ADMIN,async client=>{await client.query('SELECT ganpro_device_revoke($1)',[device.id]);});
 await expect(asRole(null,async client=>client.query("SELECT ganpro_device_exchange($1,'ping')",[hash]),'service_role')).rejects.toThrow('GANPRO_UNAUTHORIZED');
 await expect(asRole(ADVISOR,async client=>client.query("SELECT ganpro_device_register($1,'Otro')",[FIELD]))).rejects.toThrow('GANPRO_FORBIDDEN');
});
it('field users prepare sales while only administration confirms money movements',async()=>{
 await expect(command('finance.account',{nombre:'A',saldo_inicial:'0',fecha:Date.now()-1000},undefined,FIELD)).rejects.toThrow('GANPRO_FORBIDDEN');
});
it('reviews a legacy weight without changing its value or date and rejects an unversioned rewrite',async()=>{
 await command('stock.generic',{cantidad:1,sexo:'H',categoria:'Vaca'});
 const animal=(await pool.query('SELECT id FROM animals')).rows[0].id;
 const date=Date.now()-86400000;
 await pool.query("INSERT INTO eventos(id,animal_id,tipo,valor,timestamp) VALUES('legacy', $1,'PESO_ORIGEN_PENDIENTE',300,$2)",[animal,date]);
 const version=(await pool.query("SELECT server_updated_at FROM eventos WHERE id='legacy'")).rows[0].server_updated_at;
 const data={id:'legacy',origen:'INDIVIDUAL',expected_version:version,motivo:'Registro de balanza confirmado'};
 await expect(command('stock.weight-review',data,undefined,FIELD)).rejects.toThrow('GANPRO_FORBIDDEN');
 await command('stock.weight-review',data);
 expect((await pool.query("SELECT tipo,origen_peso,valor,timestamp FROM eventos WHERE id='legacy'")).rows[0]).toEqual({tipo:'PESAJE',origen_peso:'INDIVIDUAL',valor:300,timestamp:String(date)});
 await expect(command('stock.weight-review',data)).rejects.toThrow('GANPRO_CONFLICT');
 await expect(pool.query("UPDATE eventos SET tipo='PESO_ESTIMADO' WHERE id='legacy'")).rejects.toThrow('GANPRO_FORBIDDEN');
 await expect(pool.query("UPDATE eventos SET valor=0 WHERE id='legacy'")).rejects.toThrow('GANPRO_INVALID_INPUT');
});
it('replays device authorization once after a lost response without creating another credential',async()=>{
 const key=randomUUID();
 const register=(name:string)=>asRole(ADMIN,async client=>(await client.query('SELECT ganpro_device_register($1,$2,$3) data',[FIELD,name,key])).rows[0].data);
 const first=await register('Teléfono');expect(await register('Teléfono')).toEqual(first);
 expect((await pool.query('SELECT count(*)::int n FROM dispositivos_campo')).rows[0].n).toBe(1);
 await expect(register('Otro teléfono')).rejects.toThrow('GANPRO_IDEMPOTENCY_CONFLICT');
});
