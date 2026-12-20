import {Pool} from 'pg';
import {readFile,readdir} from 'node:fs/promises';
import {randomUUID} from 'node:crypto';
const url=new URL(process.env.GANPRO_TEST_DATABASE_URL??'');
if(!['localhost','127.0.0.1'].includes(url.hostname)||!url.pathname.endsWith('_tests'))throw Error('Local test database required');
const name=`ganpro_physical_${randomUUID().replaceAll('-','').slice(0,12)}_tests`;
const admin=new Pool({connectionString:url.toString(),max:1}),root=new URL('../../supabase/',import.meta.url);
const actor='10000000-0000-4000-8000-000000000009',quote=value=>'"'+value.replaceAll('"','""')+'"';
let pool,created=false;
try{
 await admin.query(`CREATE DATABASE "${name}"`);created=true;const child=new URL(url);child.pathname='/'+name;
 pool=new Pool({connectionString:child.toString(),max:1});
 await pool.query(await readFile(new URL('./bootstrap.sql',import.meta.url),'utf8'));
 for(const file of (await readdir(new URL('migrations/',root))).filter(file=>file.endsWith('.sql')).sort()){
  if(Number(file.match(/(\d{6})_/)[1])>95)continue;
  await pool.query(await readFile(new URL('migrations/'+file,root),'utf8'));
 }
 await pool.query('INSERT INTO auth.users(id,email) VALUES($1,$2)',[actor,'physical-upgrade@test.invalid']);
 await pool.query("UPDATE perfiles SET aprobado=true,rol='admin' WHERE id=$1",[actor]);
 await pool.query("INSERT INTO animals(id,id_caravana,sexo,categoria) VALUES('preserved','PRESERVED','H','Vaca')");
 await pool.query("INSERT INTO eventos(id,animal_id,tipo,timestamp) VALUES('initial','preserved','ALTA_INICIAL',1)");
 const specs=(await pool.query("SELECT table_name,jsonb_agg(column_name ORDER BY ordinal_position) columns FROM information_schema.columns WHERE table_schema='public' AND table_name IN(SELECT tablename FROM pg_tables WHERE schemaname='public' AND tablename<>'sync_clock') GROUP BY table_name ORDER BY table_name")).rows;
 const snapshot=async()=>{
  const result={};for(const spec of specs){
   result[spec.table_name]=(await pool.query(`SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY to_jsonb(x)::text),'[]') data FROM(SELECT ${spec.columns.map(quote).join(',')} FROM public.${quote(spec.table_name)}) x`)).rows[0].data;
  }return JSON.stringify(result);
 };
 const before=await snapshot(),upgrade=await readFile(new URL('upgrade-95-to-96.sql',root),'utf8');
 await pool.query(upgrade);
 if(await snapshot()!==before)throw Error('Physical upgrade changed original rows');
 await pool.query('BEGIN;SET LOCAL ROLE authenticated');
 await pool.query("SELECT set_config('request.jwt.claims',$1,true)",[JSON.stringify({sub:actor,role:'authenticated'})]);
 const status=(await pool.query('SELECT ganpro_v1_capabilities() data')).rows[0].data;
 if(status.version!==96||!status.physical_corrections)throw Error('Physical contract missing');
 await pool.query('ROLLBACK');
 let rejected=false;try{await pool.query(upgrade);}catch{rejected=true;await pool.query('ROLLBACK');}
 if(!rejected||await snapshot()!==before)throw Error('Repeated upgrade was not rejected safely');
 console.log('95→96 preserved every original application column and row; capabilities verified; repeated upgrade rejected.');
}finally{await pool?.end();if(created)await admin.query(`DROP DATABASE "${name}"`);await admin.end();}
