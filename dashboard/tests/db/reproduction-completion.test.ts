import {beforeEach,afterAll,it,expect} from 'vitest';
import {randomUUID} from 'node:crypto';
import {pool,fixture,command,entry,DATE,ADMIN,asRole} from './fixtures';
import {managementSchema} from '../../lib/management/schema';
import {reproductiveCohort} from '../../lib/calc/reproductive-cohort';
beforeEach(fixture);afterAll(()=>pool.end());
async function purchased(){
 await entry(['MOTHER'],{sexo:'H',categoria:'Vaca',lote_destino_id:'l1'});
 const mother=(await pool.query("SELECT id FROM animals WHERE id_caravana='MOTHER'")).rows[0].id;
 const cycle=await command('repro.acquired',{madre_id:mother,fecha:DATE,notas:'Preñez acreditada en comprobante de compra'});
 return {mother,id:cycle.id};
}
it('records purchased pregnancy and twin calves once without inventing a service or initial weights',async()=>{
 const cycle=await purchased(),key=randomUUID();
 const data={id:cycle.id,fecha:DATE+86400000,crias:[{sexo:'H'},{sexo:'M',caravana:'TWIN-2',peso:35}]};
 const first=await command('repro.birth',data,key);expect(await command('repro.birth',data,key)).toEqual(first);
 expect((await pool.query('SELECT count(*)::int n FROM repro_crias')).rows[0].n).toBe(2);
 expect((await pool.query('SELECT count(*)::int n FROM animals WHERE madre_id=$1',[cycle.mother])).rows[0].n).toBe(2);
 const raw=await asRole(ADMIN,async client=>(await client.query("SELECT ganpro_management_sections(ARRAY['ciclos']) data")).rows[0].data);
 const cycles=managementSchema.shape.ciclos.parse(raw.ciclos);
 expect(cycles[0]).toMatchObject({origen:'COMPRADA',servicio_id:null,fecha_servicio:null});expect(cycles[0].crias).toHaveLength(2);
 expect(reproductiveCohort([],cycles,[],Date.now()).registrados).toBe(0);
 const unknown=(await pool.query("SELECT a.peso_actual FROM animals a WHERE madre_id=$1 AND a.visual_pendiente",[cycle.mother])).rows[0];
 expect(unknown.peso_actual).toBeNull();
});
it('weans twins separately, preserves the remaining calf and counts both weights',async()=>{
 const cycle=await purchased();await command('repro.birth',{id:cycle.id,fecha:DATE+86400000,crias:[{sexo:'H',caravana:'T1'},{sexo:'M',caravana:'T2'}]});
 const children=(await pool.query('SELECT animal_id FROM repro_crias ORDER BY animal_id')).rows;
 await expect(command('repro.stage',{id:cycle.id,etapa:'DESTETE',fecha:DATE+2*86400000,peso:100})).rejects.toThrow('GANPRO_SELECT_CALF');
 await command('repro.stage',{id:cycle.id,etapa:'DESTETE',ternero_id:children[0].animal_id,fecha:DATE+2*86400000,peso:100});
 expect((await pool.query('SELECT estado FROM repro_ciclos')).rows[0].estado).toBe('PARIDA');
 await command('repro.stage',{id:cycle.id,etapa:'DESTETE',ternero_id:children[1].animal_id,fecha:DATE+2*86400000,peso:110});
 expect((await pool.query('SELECT estado,peso_destete FROM repro_ciclos')).rows[0]).toEqual({estado:'DESTETADA',peso_destete:'210.00'});
});
it('rolls back all calves when a later identification is invalid and rejects loss while a calf lives',async()=>{
 const cycle=await purchased();
 await expect(command('repro.birth',{id:cycle.id,fecha:DATE+86400000,crias:[{sexo:'H',caravana:'SAME'},{sexo:'M',caravana:'SAME'}]})).rejects.toThrow();
 expect((await pool.query('SELECT count(*)::int n FROM repro_crias')).rows[0].n).toBe(0);
 expect((await pool.query('SELECT count(*)::int n FROM animals')).rows[0].n).toBe(1);
 await command('repro.birth',{id:cycle.id,fecha:DATE+86400000,crias:[{sexo:'H'}]});
 await expect(command('repro.stage',{id:cycle.id,etapa:'PERDIDA',fecha:DATE+2*86400000})).rejects.toThrow('GANPRO_CONFLICT');
});
it('rejects circular parentage and keeps unknown parents explicit',async()=>{
 await entry(['A','B'],{sexo:'H',categoria:'Vaca'});
 const animals=(await pool.query('SELECT id,server_updated_at FROM animals ORDER BY id')).rows;
 await command('repro.parentage',{id:animals[0].id,expected_version:animals[0].server_updated_at,madre_id:animals[1].id,notas:'Registro de nacimiento'});
 await expect(command('repro.parentage',{id:animals[1].id,expected_version:animals[1].server_updated_at,madre_id:animals[0].id,notas:'Relación imposible'})).rejects.toThrow('GANPRO_CONFLICT');
 expect((await pool.query('SELECT padre_id FROM animals WHERE id=$1',[animals[0].id])).rows[0].padre_id).toBeNull();
});
