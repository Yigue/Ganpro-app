import {Pool} from 'pg';
import {readFile,readdir} from 'node:fs/promises';
import {randomUUID} from 'node:crypto';
const url=new URL(process.env.GANPRO_TEST_DATABASE_URL??'');
if(!['localhost','127.0.0.1'].includes(url.hostname)||!url.pathname.endsWith('_tests'))throw new Error('Dedicated local _tests database required');
const name=`ganpro_completion_${randomUUID().replaceAll('-','').slice(0,12)}_tests`;
const admin=new Pool({connectionString:url.toString(),max:1}),root=new URL('../../supabase/',import.meta.url);
let pool,created=false;
try{
 await admin.query(`CREATE DATABASE "${name}"`);created=true;
 const child=new URL(url);child.pathname='/'+name;pool=new Pool({connectionString:child.toString(),max:1});
 await pool.query(await readFile(new URL('./bootstrap.sql',import.meta.url),'utf8'));
 for(const file of (await readdir(new URL('migrations/',root))).filter(file=>file.endsWith('.sql')).sort()){
  if(Number(file.match(/(\d{6})_/)[1])>83)continue;
  await pool.query(await readFile(new URL('migrations/'+file,root),'utf8'));
 }
 const actor='10000000-0000-4000-8000-000000000009';
 await pool.query('INSERT INTO auth.users(id,email) VALUES($1,$2)',[actor,'upgrade@test.invalid']);
 await pool.query("UPDATE perfiles SET rol='admin',aprobado=true WHERE id=$1",[actor]);
 await pool.query("SELECT set_config('request.jwt.claims',$1,false)",[JSON.stringify({sub:actor,role:'authenticated'})]);
 await pool.query("INSERT INTO lotes(id,nombre) VALUES('old-lot','Cría')");
 await pool.query("INSERT INTO animals(id,id_caravana,sexo,categoria,lote_id) VALUES('mother','MOTHER','H','Vaca','old-lot'),('calf','CALF','H','Ternera','old-lot')");
 await pool.query("INSERT INTO eventos(id,animal_id,tipo,valor,timestamp) VALUES('weight','mother','PESO_ORIGEN_PENDIENTE',300,1)");
 await pool.query("INSERT INTO servicios(id,temporada,lote_id,toros,fecha_entrada) VALUES('old-service','2026','old-lot','{}',1)");
 await pool.query("INSERT INTO repro_ciclos(id,madre_id,servicio_id,fecha_servicio,estado,fecha_parto,ternero_id) VALUES('old-cycle','mother','old-service',1,'PARIDA',2,'calf')");
 await pool.query("INSERT INTO movimientos_financieros(id,tipo,categoria,monto,fecha) VALUES('legacy-doc','GASTO','SANIDAD',100,1)");
 await pool.query("INSERT INTO operations_catalog(id,nombre,tipo) VALUES('old-drug','Medicamento','TRATAMIENTO')");
 await pool.query(`BEGIN;ALTER TABLE operation_logs DISABLE TRIGGER capture_recipients;
 INSERT INTO operation_logs(id,animal_id,operation_id,fecha_aplicacion,costo_total,responsable) VALUES('old-individual','mother','old-drug',2,120,'Veterinario');
 ALTER TABLE operation_logs ENABLE TRIGGER capture_recipients;COMMIT;`);
 const originalTables=(await pool.query("SELECT tablename FROM pg_tables WHERE schemaname='public' ORDER BY tablename")).rows.map(row=>row.tablename);
 const snapshot=async()=>{
  const result={};
  for(const table of originalTables){
   const excluded=table==='movimientos_financieros'?['es_capital']:table==='activos_empresa'?['movimiento_id','fecha_adquisicion','anulado_en','server_updated_at']:table==='repro_ciclos'?['origen','fecha_ingreso','respaldo']:table==='operation_logs'?['respaldo_destinatarios','receptores_fijados','cantidad_animales','server_updated_at','updated_at']:table==='dispositivos_campo'?['ultimo_intercambio','ultima_accion']:[];
   result[table]=(await pool.query(`SELECT coalesce(jsonb_agg(to_jsonb(t)-$1::text[] ORDER BY to_jsonb(t)::text),'[]') rows FROM public."${table}" t`,[excluded])).rows[0].rows;
  }
  return JSON.stringify(result);
 };
 const before=await snapshot(),upgrade=await readFile(new URL('upgrade-83-to-95.sql',root),'utf8');
 await pool.query('BEGIN;ALTER TABLE activos_empresa RENAME TO missing_assets');
 let partial=false;
 try{await pool.query(upgrade);}catch{partial=true;await pool.query('ROLLBACK');}
 if(!partial)throw Error('Incomplete baseline accepted');
 await pool.query(upgrade);
 // command audit/clock advance when the known historical calf link is preserved in the new table.
 const after=JSON.parse(await snapshot()),previous=JSON.parse(before);
 for(const table of originalTables.filter(table=>!['command_audit','sync_clock','aplicacion_animales'].includes(table))){
  if(JSON.stringify(after[table])!==JSON.stringify(previous[table]))throw Error('Original table changed: '+table);
 }
 if((await pool.query("SELECT animal_id FROM aplicacion_animales WHERE aplicacion_id='old-individual'")).rows[0]?.animal_id!=='mother')throw Error('Explicit original recipient not preserved');
 if((await pool.query("SELECT costo_total,responsable,receptores_fijados FROM operation_logs WHERE id='old-individual'")).rows[0].costo_total!=='120.00')throw Error('Original cost changed');
 if((await pool.query("SELECT animal_id FROM repro_crias WHERE ciclo_id='old-cycle'")).rows[0]?.animal_id!=='calf')throw Error('Historical offspring was not retained');
 await pool.query('BEGIN;SET LOCAL ROLE authenticated');
 await pool.query("SELECT set_config('request.jwt.claims',$1,true)",[JSON.stringify({sub:actor,role:'authenticated'})]);
 if((await pool.query('SELECT ganpro_v1_capabilities() status')).rows[0].status.version!==95)throw Error('Missing contract');
 await pool.query('ROLLBACK');
 let repeated=false;try{await pool.query(upgrade);}catch{repeated=true;await pool.query('ROLLBACK');}
 if(!repeated)throw Error('Repeated upgrade accepted');
 console.log('83→95: original tables preserved; known calf linked without new animal; incomplete baseline and repeated upgrade rejected atomically.');
}finally{
 await pool?.end();if(created)await admin.query(`DROP DATABASE "${name}"`);await admin.end();
}
