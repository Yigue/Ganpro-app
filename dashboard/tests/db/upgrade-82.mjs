import {Pool} from 'pg';
import {readFile,readdir} from 'node:fs/promises';
import {randomUUID} from 'node:crypto';
const url=new URL(process.env.GANPRO_TEST_DATABASE_URL??'');
if(!['localhost','127.0.0.1'].includes(url.hostname)||!url.pathname.endsWith('_tests'))throw new Error('Dedicated local _tests database required');
const name=`ganpro_upgrade_${randomUUID().replaceAll('-','').slice(0,12)}_tests`;
const admin=new Pool({connectionString:url.toString(),max:1});
let pool,created=false;
const root=new URL('../../supabase/',import.meta.url);
try{
 await admin.query(`CREATE DATABASE "${name}"`);created=true;
 const child=new URL(url);child.pathname='/'+name;pool=new Pool({connectionString:child.toString(),max:1});
 await pool.query(await readFile(new URL('./bootstrap.sql',import.meta.url),'utf8'));
 for(const file of (await readdir(new URL('migrations/',root))).filter(f=>f.endsWith('.sql')).sort()){
  const number=Number(file.match(/(\d{6})_/)[1]);if(number>62)continue;
  await pool.query(await readFile(new URL('migrations/'+file,root),'utf8'));
 }
 await pool.query("INSERT INTO lotes(id,nombre) VALUES('upgrade-lot','Cría');INSERT INTO potreros(id,nombre) VALUES('upgrade-paddock','Norte')");
 await pool.query("INSERT INTO animals(id,id_caravana,rfid,sexo,categoria,lote_id,potrero_id) VALUES('upgrade-animal','UPGRADE','982111000000001','H','Vaca','upgrade-lot','upgrade-paddock')");
 await pool.query("INSERT INTO eventos(id,animal_id,tipo,valor,timestamp) VALUES('legacy-weight','upgrade-animal','PESAJE',300,public.ganpro_now_ms())");
 await pool.query("INSERT INTO movimientos_financieros(tipo,categoria,monto,fecha,descripcion) VALUES('GASTO','SANIDAD',100,public.ganpro_now_ms(),'Anterior sin inventar pago')");
 const snapshot=async()=>(await pool.query(`SELECT jsonb_build_object('animals',(SELECT jsonb_agg(a) FROM animals a),
 'events',(SELECT jsonb_agg(jsonb_build_object('id',e.id,'animal_id',e.animal_id,'valor',e.valor,'timestamp',e.timestamp,'notas',e.notas)) FROM eventos e),'documents',(SELECT jsonb_agg(to_jsonb(m)-'tercero_id') FROM movimientos_financieros m),
 'lots',(SELECT jsonb_agg(l) FROM lotes l),'paddocks',(SELECT jsonb_agg(p) FROM potreros p)) data`)).rows[0].data;
 const before=await snapshot();
 const upgrade=await readFile(new URL('upgrade-62-to-82.sql',root),'utf8');
 await pool.query('DROP FUNCTION public.ganpro_analysis_capabilities()');
 let partialRejected=false;
 try{await pool.query(upgrade);}catch{partialRejected=true;await pool.query('ROLLBACK');}
 if(!partialRejected||(await pool.query("SELECT to_regclass('public.dispositivos_campo') present")).rows[0].present)throw new Error('Incomplete base was not rejected atomically');
 await pool.query("CREATE FUNCTION public.ganpro_analysis_capabilities() RETURNS jsonb LANGUAGE sql AS $$ SELECT '{}'::jsonb $$");
 await pool.query(upgrade);
 if(JSON.stringify(await snapshot())!==JSON.stringify(before))throw new Error('Upgrade changed existing records');
 const event=(await pool.query("SELECT tipo,origen_peso FROM eventos WHERE id='legacy-weight'")).rows[0];
 if(event.tipo!=='PESO_ORIGEN_PENDIENTE'||event.origen_peso!=='LEGADO')throw new Error('Legacy source must require explicit review');
 await pool.query("INSERT INTO auth.users(id,email) VALUES('10000000-0000-4000-8000-000000000009','upgrade@test.invalid');UPDATE perfiles SET rol='admin',aprobado=true WHERE email='upgrade@test.invalid'");
 await pool.query("SELECT set_config('request.jwt.claims','{\"sub\":\"10000000-0000-4000-8000-000000000009\",\"role\":\"authenticated\"}',false)");
 const capability=(await pool.query('SELECT ganpro_v1_capabilities() data')).rows[0].data;
 if(capability.version!==82)throw new Error('Upgrade did not install the V1 contract');
 let rejected=false;
 try{await pool.query(upgrade);}catch{rejected=true;await pool.query('ROLLBACK');}
 if(!rejected||JSON.stringify(await snapshot())!==JSON.stringify(before))throw new Error('Repeated upgrade did not fail safely');
 console.log('62→82 preserved identities, RFID, weights, dates, documents, lots and paddocks; legacy weight source requires review; incomplete base and repeated application rejected atomically.');
}finally{
 await pool?.end();
 if(created)await admin.query(`DROP DATABASE "${name}"`);
 await admin.end();
}
