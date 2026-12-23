import {Pool} from 'pg';
import {readFile,readdir} from 'node:fs/promises';
import {randomUUID} from 'node:crypto';
const url=new URL(process.env.GANPRO_TEST_DATABASE_URL??'');
if(!['localhost','127.0.0.1'].includes(url.hostname)||!url.pathname.endsWith('_tests'))throw Error('Local test database required');
const name=`ganpro_benchmark_${randomUUID().replaceAll('-','').slice(0,12)}_tests`;
const admin=new Pool({connectionString:url.toString(),max:1}),root=new URL('../../supabase/',import.meta.url);
const actor='10000000-0000-4000-8000-000000000009',count=10000;
let pool,created=false;
try{
 await admin.query(`CREATE DATABASE "${name}"`);created=true;const child=new URL(url);child.pathname='/'+name;
 pool=new Pool({connectionString:child.toString(),max:1});
 await pool.query(await readFile(new URL('./bootstrap.sql',import.meta.url),'utf8'));
 for(const file of (await readdir(new URL('migrations/',root))).filter(file=>file.endsWith('.sql')).sort())await pool.query(await readFile(new URL('migrations/'+file,root),'utf8'));
 await pool.query('INSERT INTO auth.users(id,email) VALUES($1,$2)',[actor,'benchmark@test.invalid']);
 await pool.query("UPDATE perfiles SET aprobado=true,rol='admin' WHERE id=$1",[actor]);
 await pool.query("SELECT set_config('ganpro.command','finance.document',false)");
 const ts=Date.now()-86400000;
 await pool.query("INSERT INTO animals(id,id_caravana,sexo,categoria) SELECT 'bench-'||i,'B-'||i,'H','Vaca' FROM generate_series(1,$1::int) i",[count]);
 await pool.query("INSERT INTO eventos(animal_id,tipo,timestamp) SELECT id,'ALTA_INICIAL',$1 FROM animals",[ts]);
 await pool.query("INSERT INTO movimientos_financieros(id,tipo,categoria,monto,fecha,ledger_version,vencimiento) SELECT 'bench-doc-'||i,'GASTO','SANIDAD',1,$1,1,$1 FROM generate_series(1,$2::int) i",[ts,count]);
 await pool.query('ANALYZE');
 const metrics={animals:count,documents:count,runs:5,scope:'Local PostgreSQL; RPC serialization and network, excluding Next/browser and real WAN.'};
 for(const [key,sql,params] of [
  ['ledger','SELECT ganpro_ledger_snapshot($1) data',[new Intl.DateTimeFormat('en-CA',{timeZone:'America/Argentina/Buenos_Aires',year:'numeric',month:'2-digit'}).format(new Date()).replace('/','-')]],
  ['review','SELECT ganpro_operations_status() data',[]],
 ]){
  if(key==='ledger'){
   const date=new Date(ts);params[0]=new Intl.DateTimeFormat('sv-SE',{timeZone:'America/Argentina/Buenos_Aires',year:'numeric',month:'2-digit'}).format(date);
  }
  const samples=[];let last;
  for(let iteration=0;iteration<5;iteration++){
   const client=await pool.connect();
   try{
    await client.query('BEGIN;SET LOCAL ROLE authenticated');await client.query("SELECT set_config('request.jwt.claims',$1,true)",[JSON.stringify({sub:actor,role:'authenticated'})]);
    const start=performance.now();last=(await client.query(sql,params)).rows[0].data;samples.push(performance.now()-start);
   }finally{await client.query('ROLLBACK');client.release();}
  }
  samples.sort((a,b)=>a-b);metrics[key]={median_ms:Math.round(samples[2]),max_ms:Math.round(samples[4]),bytes:Buffer.byteLength(JSON.stringify(last))};
  if(key==='ledger'&&last.documentos.length!==count)throw Error('Ledger omitted documents');
 }
 console.log(JSON.stringify(metrics,null,2));
}finally{await pool?.end();if(created)await admin.query(`DROP DATABASE "${name}"`);await admin.end();}
