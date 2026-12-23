import {beforeEach,afterAll,it,expect} from 'vitest';
import {randomUUID} from 'node:crypto';
import {pool,fixture,command,entry,DATE,FIELD,ADMIN} from './fixtures';
beforeEach(fixture);afterAll(()=>pool.end());
async function source(tag:string,type:string){
 const animal=(await pool.query('SELECT * FROM animals WHERE id_caravana=$1',[tag])).rows[0];
 const event=(await pool.query('SELECT * FROM eventos WHERE animal_id=$1 AND tipo=$2 ORDER BY timestamp DESC LIMIT 1',[animal.id,type])).rows[0];
 return {animal,event,data:{id:event.id,origen:'EVENTO',expected_version:event.server_updated_at,animal_version:animal.server_updated_at,fecha:DATE+2000,motivo:'Error de captura respaldado'}};
}
it('reverses a mistaken death once with an attributed link, no new money and preserved event',async()=>{
 await entry(['LIVE']);await command('stock.movement',{tipo:'MUERTE',caravanas:['LIVE'],fecha:DATE+1000});
 const {animal,event,data}=await source('LIVE','MUERTE'),key=randomUUID();
 const first=await command('stock.movement-reverse',data,key);expect(await command('stock.movement-reverse',data,key)).toEqual(first);
 expect((await pool.query('SELECT estado FROM animals WHERE id=$1',[animal.id])).rows[0].estado).toBe('ACTIVO');
 expect((await pool.query('SELECT tipo FROM eventos WHERE id=$1',[event.id])).rows[0].tipo).toBe('MUERTE');
 expect((await pool.query('SELECT correccion_de FROM eventos WHERE correccion_de=$1',[event.id])).rows[0].correccion_de).toBe(event.id);
 expect((await pool.query('SELECT count(*)::int n FROM asientos_caja')).rows[0].n).toBe(0);
 await expect(command('stock.movement-reverse',data,randomUUID(),FIELD)).rejects.toThrow('GANPRO_FORBIDDEN');
});
it('reverses a group transfer including a genuinely empty origin without changing headcount',async()=>{
 await command('stock.generic',{cantidad:1,sexo:'H',categoria:'Vaca'});
 const before=(await pool.query('SELECT * FROM animals')).rows[0];
 await command('stock.movement',{tipo:'TRASLADO',animal_ids:[before.id],fecha:Date.now(),lote_destino_id:'l1',potrero_destino_id:'p1'});
 const move=(await pool.query('SELECT * FROM animal_movements')).rows[0],current=(await pool.query('SELECT * FROM animals')).rows[0];
 await command('stock.movement-reverse',{id:move.id,origen:'TRASLADO',expected_version:move.server_updated_at,animal_version:current.server_updated_at,fecha:Date.now(),motivo:'Destino incorrecto'});
 expect((await pool.query('SELECT lote_id,potrero_id,estado FROM animals')).rows[0]).toEqual({lote_id:null,potrero_id:null,estado:'ACTIVO'});
 expect((await pool.query('SELECT count(*)::int n FROM animal_movements')).rows[0].n).toBe(2);
});
it('refuses later facts, closed original dates and reused identities without partial restoration',async()=>{
 await entry(['USED']);await command('stock.movement',{tipo:'MUERTE',caravanas:['USED'],fecha:DATE+1000});
 const first=await source('USED','MUERTE');await entry(['USED'],{fecha:DATE+1500});
 await expect(command('stock.movement-reverse',first.data)).rejects.toThrow('GANPRO_TAG_REUSE_CONFLICT');
 expect((await pool.query('SELECT estado FROM animals WHERE id=$1',[first.animal.id])).rows[0].estado).toBe('MUERTO');
 expect((await pool.query('SELECT count(*)::int n FROM stock_correcciones')).rows[0].n).toBe(0);
 await pool.query('INSERT INTO cierres_caja(hasta,actor_id) VALUES($1,$2)',[DATE+1000,ADMIN]);
 await expect(command('stock.movement-reverse',{...first.data,fecha:DATE+3000})).rejects.toThrow();
});
it('keeps a correction between inventory cuts out of biological growth and operating gain',async()=>{
 await entry(['REV'],{fecha:DATE,kg:300});await command('stock.movement',{tipo:'MUERTE',caravanas:['REV'],fecha:DATE+1000});
 const tick=(await pool.query('SELECT last_ms FROM sync_clock')).rows[0].last_ms;
 await pool.query("INSERT INTO inventario_cierres(fecha,receipt_tick,cabezas,kg,valor_animales,valor_insumos,animales,insumos,actor_id) VALUES($1,$2,0,0,0,0,'[]','[]',$3)",[Date.now()-86400000,tick,ADMIN]);
 const {data}=await source('REV','MUERTE');await command('stock.movement-reverse',{...data,fecha:Date.now()-1000,kg_confirmados:300,valor_confirmado:'600'});
 await command('inventory.close',{fecha:Date.now(),precios:{Novillo:'2'}});
 const result=(await pool.query('SELECT resultado FROM inventario_cierres WHERE resultado IS NOT NULL')).rows[0].resultado;
 expect(result).toMatchObject({produccion_kg:0,margen:0,ajuste_kg:300,ajuste_valor:600});
});
it('leaves missing physical and valuation evidence unknown when correcting a mistaken birth',async()=>{
 await command('stock.movement',{tipo:'NACIMIENTO',caravanas:['ERR'],sexo:'H',categoria:'Ternera',fecha:DATE,kg:30});
 const tick=(await pool.query('SELECT last_ms FROM sync_clock')).rows[0].last_ms;
 await pool.query("INSERT INTO inventario_cierres(fecha,receipt_tick,cabezas,kg,valor_animales,valor_insumos,animales,insumos,actor_id) VALUES($1,$2,1,30,60,0,'[]','[]',$3)",[Date.now()-86400000,tick,ADMIN]);
 const {data}=await source('ERR','NACIMIENTO');await command('stock.movement-reverse',{...data,fecha:Date.now()-1000});
 await command('inventory.close',{fecha:Date.now(),precios:{}});
 expect((await pool.query('SELECT resultado FROM inventario_cierres WHERE resultado IS NOT NULL')).rows[0].resultado).toMatchObject({produccion_kg:null,margen:null,correcciones_pendientes:true});
});
it('reverses twins atomically and retains their history before a new valid birth',async()=>{
 await entry(['MOTHER'],{sexo:'H',categoria:'Vaca'});const mother=(await pool.query("SELECT id FROM animals WHERE id_caravana='MOTHER'")).rows[0].id;
 const cycle=await command('repro.acquired',{madre_id:mother,fecha:DATE,notas:'Preñez adquirida'});
 await command('repro.birth',{id:cycle.id,fecha:DATE+1000,crias:[{sexo:'H'},{sexo:'M'}]});
 const current=(await pool.query('SELECT * FROM repro_ciclos')).rows[0],children=(await pool.query('SELECT a.id,a.server_updated_at FROM animals a JOIN repro_crias c ON c.animal_id=a.id')).rows;
 await command('repro.birth-reverse',{id:cycle.id,expected_version:current.version,crias_version:Object.fromEntries(children.map(child=>[child.id,child.server_updated_at])),fecha:DATE+2000,motivo:'Parto cargado a la madre equivocada'});
 expect((await pool.query('SELECT estado,fecha_parto FROM repro_ciclos')).rows[0]).toEqual({estado:'PRENADA',fecha_parto:null});
 expect((await pool.query('SELECT count(*)::int n FROM repro_crias WHERE anulado_en IS NOT NULL')).rows[0].n).toBe(2);
 await command('repro.birth',{id:cycle.id,fecha:DATE+3000,crias:[{sexo:'H'}]});
 await command('repro.stage',{id:cycle.id,etapa:'DESTETE',fecha:DATE+4000,peso:100});
 expect((await pool.query('SELECT estado,peso_destete FROM repro_ciclos')).rows[0]).toMatchObject({estado:'DESTETADA',peso_destete:'100.00'});
});
it('refuses a birth correction when a later individual weight already depends on that animal',async()=>{
 await command('stock.movement',{tipo:'NACIMIENTO',caravanas:['LATER'],sexo:'H',categoria:'Ternera',fecha:DATE,kg:30});
 const {data,animal}=await source('LATER','NACIMIENTO');
 await pool.query("INSERT INTO eventos(animal_id,tipo,timestamp,valor) VALUES($1,'PESAJE',$2,40)",[animal.id,DATE+1000]);
 await expect(command('stock.movement-reverse',data)).rejects.toThrow('GANPRO_POSTERIOR_FACTS');
 expect((await pool.query('SELECT estado FROM animals WHERE id=$1',[animal.id])).rows[0].estado).toBe('ACTIVO');
});
it('does not restate an original physical fact inside an already closed period',async()=>{
 await entry(['CLOSED']);await command('stock.movement',{tipo:'MUERTE',caravanas:['CLOSED'],fecha:DATE+1000});
 const {data}=await source('CLOSED','MUERTE');
 await pool.query('INSERT INTO cierres_caja(hasta,actor_id) VALUES($1,$2)',[DATE+1000,ADMIN]);
 await expect(command('stock.movement-reverse',data)).rejects.toThrow('GANPRO_CLOSED_PERIOD');
 expect((await pool.query('SELECT count(*)::int n FROM stock_correcciones')).rows[0].n).toBe(0);
});
