import {randomUUID} from 'node:crypto';
import {beforeEach,afterAll,it,expect} from 'vitest';
import {pool,fixture,command,entry,DATE,FIELD} from './fixtures';
beforeEach(fixture); afterAll(()=>pool.end());
async function setup() {
 await entry(['FEED1'],{lote_destino_id:'l1'});
 await pool.query("INSERT INTO suplementos(id,nombre,tipo,materia_seca_pct,stock_kg) VALUES('food','Maíz','MAIZ',90,100);INSERT INTO raciones(id,nombre) VALUES('recipe','Mezcla')");
 await command('supply.open',{nombre:'Maíz',tipo:'ALIMENTO',unidad:'KG',suplemento_id:'food',cantidad:100,valor_inicial:'100',fecha:DATE});
 await command('nutrition.formula',{racion_id:'recipe',items:[{suplemento_id:'food',porcentaje:100}]});
 return Number((await pool.query('SELECT formula_version FROM raciones')).rows[0].formula_version);
}
const delivery=(version:number)=>({potrero_id:'p1',lote_id:'l1',racion_id:'recipe',formula_version:version,cantidad_kg:10,fecha:DATE,notas:'Captura de campo'});
it('rejects a reformulated offline delivery without consuming ingredients or creating cost',async()=>{
 const captured=await setup();
 await command('nutrition.formula',{racion_id:'recipe',items:[{suplemento_id:'food',porcentaje:100}]});
 await expect(command('nutrition.deliver',delivery(captured),randomUUID(),FIELD)).rejects.toThrow('GANPRO_CONFLICT');
 expect(Number((await pool.query('SELECT cantidad FROM insumos_campo')).rows[0].cantidad)).toBe(100);
 expect((await pool.query('SELECT count(*)::int n FROM potrero_feeding_logs')).rows[0].n).toBe(0);
});
it('returns one receipt after a lost response even when the recipe was subsequently changed',async()=>{
 const captured=await setup(), key=randomUUID(), data=delivery(captured);
 const first=await command('nutrition.deliver',data,key,FIELD);
 await command('nutrition.formula',{racion_id:'recipe',items:[{suplemento_id:'food',porcentaje:100}]});
 const replay=await command('nutrition.deliver',data,key,FIELD);
 expect(replay.id).toBe(first.id);
 const log=(await pool.query('SELECT cantidad_kg,kg_materia_seca,costo_total FROM potrero_feeding_logs')).rows[0];
 expect(Number(log.cantidad_kg)).toBe(10);expect(Number(log.kg_materia_seca)).toBe(9);expect(Number(log.costo_total)).toBe(10);
 expect(Number((await pool.query('SELECT cantidad FROM insumos_campo')).rows[0].cantidad)).toBe(90);
});
it('does not permit resetting a recipe revision or public access to its private helpers',async()=>{
 const version=await setup();
 await expect(pool.query('UPDATE raciones SET formula_version=0')).rejects.toThrow('GANPRO_MANAGED_STOCK');
 expect(Number((await pool.query('SELECT formula_version FROM raciones')).rows[0].formula_version)).toBe(version);
 const grants=(await pool.query("SELECT count(*)::int n FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname IN('ganpro_recipe_revision','ganpro_recipe_version_guard','ganpro_nutrition_deliver','ganpro_nutrition_deliver_v96') AND (has_function_privilege('anon',p.oid,'EXECUTE') OR has_function_privilege('authenticated',p.oid,'EXECUTE') OR has_function_privilege('service_role',p.oid,'EXECUTE'))")).rows[0];
 expect(grants.n).toBe(0);
});
