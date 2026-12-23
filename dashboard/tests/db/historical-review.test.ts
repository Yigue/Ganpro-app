import {beforeEach,afterAll,it,expect} from 'vitest';
import {pool,fixture,command,ADMIN,DATE} from './fixtures';
beforeEach(fixture);afterAll(()=>pool.end());
const animalVersion=async()=>(await pool.query("SELECT server_updated_at FROM animals WHERE id='old'")).rows[0].server_updated_at;
async function oldAnimal(){
 await pool.query("INSERT INTO animals(id,id_caravana,sexo,categoria,lote_id) VALUES('old','OLD','H','Vaca','l1')");
 await pool.query("INSERT INTO eventos(id,animal_id,tipo,valor,timestamp) VALUES('old-weight','old','PESO_ORIGEN_PENDIENTE',300,$1)",[DATE]);
}
it('confirms only a backed initial existence and makes SQL and exposure dates agree without creating a purchase',async()=>{
 await oldAnimal();const data={id:'old',expected_version:await animalVersion(),fecha:DATE-1,motivo:'Padrón inicial firmado'};
 await expect(command('stock.opening-review',{...data,fecha:DATE+1})).rejects.toThrow('GANPRO_DATE_ORDER');
 await command('stock.opening-review',data);
 const historical=(await pool.query('SELECT * FROM ganpro_animals_at($1)',[DATE])).rows;
 expect(historical.map(row=>row.id)).toContain('old');
 expect((await pool.query("SELECT tipo FROM eventos WHERE animal_id='old' AND tipo IN('COMPRA','NACIMIENTO')")).rows).toHaveLength(0);
 expect((await pool.query('SELECT count(*)::int n FROM asientos_caja')).rows[0].n).toBe(0);
 await expect(command('stock.opening-review',data)).rejects.toThrow('GANPRO_CONFLICT');
});
it('fixes explicitly selected historical recipients without another dose, new cost or rewritten responsibility',async()=>{
 await oldAnimal();await command('stock.opening-review',{id:'old',expected_version:await animalVersion(),fecha:DATE-1,motivo:'Padrón'});
 await pool.query("INSERT INTO operations_catalog(id,nombre,tipo) VALUES('legacy-drug','Medicamento','TRATAMIENTO')");
 await pool.query(`BEGIN;ALTER TABLE operation_logs DISABLE TRIGGER capture_recipients;
 INSERT INTO operation_logs(id,lote_id,operation_id,fecha_aplicacion,fecha_fin_carencia,costo_total,responsable) VALUES('legacy-health','l1','legacy-drug',${DATE},${DATE+86400000},120,'Veterinario original');
 ALTER TABLE operation_logs ENABLE TRIGGER capture_recipients;COMMIT;`);
 const version=(await pool.query("SELECT server_updated_at FROM operation_logs WHERE id='legacy-health'")).rows[0].server_updated_at;
 await command('health.recipients-review',{id:'legacy-health',expected_version:version,animal_ids:['old'],motivo:'Acta original con destinatario'});
 expect((await pool.query("SELECT costo_total,responsable,cantidad_animales,receptores_fijados FROM operation_logs WHERE id='legacy-health'")).rows[0])
 .toEqual({costo_total:'120.00',responsable:'Veterinario original',cantidad_animales:1,receptores_fijados:true});
 expect((await pool.query('SELECT count(*)::int n FROM insumo_movimientos')).rows[0].n).toBe(0);
 expect((await pool.query('SELECT count(*)::int n FROM movimientos_financieros')).rows[0].n).toBe(0);
 await expect(command('health.recipients-review',{id:'legacy-health',expected_version:version,animal_ids:['old'],motivo:'No repetir'})).rejects.toThrow('GANPRO_NOT_FOUND');
});
it('preserves an invalid weight as discarded evidence and prevents changing a closed historical opening',async()=>{
 await oldAnimal();
 await pool.query("INSERT INTO eventos(id,animal_id,tipo,valor,timestamp) VALUES('bad-weight','old','PESAJE_INCOMPLETO',0,$1)",[DATE]);
 const row=(await pool.query("SELECT * FROM eventos WHERE id='bad-weight'")).rows[0];
 await command('stock.weight-discard',{id:row.id,expected_version:row.server_updated_at,motivo:'Archivo original sin lectura válida'});
 expect((await pool.query("SELECT valor,timestamp,tipo FROM eventos WHERE id='bad-weight'")).rows[0]).toEqual({valor:0,timestamp:row.timestamp,tipo:'PESAJE_DESCARTADO'});
 await pool.query('INSERT INTO cierres_caja(hasta,actor_id) VALUES($1,$2)',[DATE,ADMIN]);
 await expect(command('stock.opening-review',{id:'old',expected_version:await animalVersion(),fecha:DATE-1,motivo:'Padrón'})).rejects.toThrow('GANPRO_CLOSED_PERIOD');
});
