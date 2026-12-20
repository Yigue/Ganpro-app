import {Pool} from 'pg';
import {readFile,readdir} from 'node:fs/promises';
import {randomUUID} from 'node:crypto';
const url=new URL(process.env.GANPRO_TEST_DATABASE_URL??'');
if(!['localhost','127.0.0.1'].includes(url.hostname)||!url.pathname.endsWith('_tests'))throw Error('Dedicated local _tests database required');
const name='ganpro_nutrition_'+randomUUID().replaceAll('-','').slice(0,12)+'_tests';
const admin=new Pool({connectionString:url.toString(),max:1});
const root=new URL('../../supabase/migrations/',import.meta.url),latest='20261220203551_nutrition_formula_revision_guard.sql';
let pool,created=false;
try{
 await admin.query('CREATE DATABASE "'+name+'"');created=true;
 const child=new URL(url);child.pathname='/'+name;pool=new Pool({connectionString:child.toString(),max:1});
 await pool.query(await readFile(new URL('./bootstrap.sql',import.meta.url),'utf8'));
 for(const file of (await readdir(root)).filter(file=>file.endsWith('.sql')&&file<latest).sort())await pool.query(await readFile(new URL(file,root),'utf8'));
 await pool.query("INSERT INTO raciones(id,nombre,descripcion,activa) VALUES('previous','Mezcla previa','Conservar texto',true)");
 const specs=(await pool.query("SELECT table_name,jsonb_agg(column_name ORDER BY ordinal_position) columns FROM information_schema.columns WHERE table_schema='public' AND table_name IN(SELECT tablename FROM pg_tables WHERE schemaname='public' AND tablename<>'sync_clock') GROUP BY table_name ORDER BY table_name")).rows;
 const quote=value=>'"'+value.replaceAll('"','""')+'"';
 const snapshot=async()=>{const rows={};for(const spec of specs)rows[spec.table_name]=(await pool.query(`SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY to_jsonb(x)::text),'[]') data FROM(SELECT ${spec.columns.map(quote).join(',')} FROM public.${quote(spec.table_name)}) x`)).rows[0].data;return JSON.stringify(rows);};
 const original=await snapshot(),sql=await readFile(new URL('../upgrade-96-to-97.sql',root),'utf8');
 try{await pool.query(sql.replace(/COMMIT;\s*$/,'SELECT 1/0;COMMIT;'));throw Error('Expected late failure');}
 catch(error){await pool.query('ROLLBACK');if(!String(error.message).includes('division by zero'))throw error;}
 if(await snapshot()!==original)throw Error('Late failure changed original data');
 if((await pool.query("SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='raciones' AND column_name='formula_version'")).rowCount)throw Error('Late failure left a partial migration');
 await pool.query(sql);
 if(await snapshot()!==original)throw Error('Upgrade changed original rows or columns');
 if((await pool.query('SELECT formula_version FROM raciones')).rows[0].formula_version!=='0')throw Error('Invalid initial recipe revision');
 try{await pool.query(sql);throw Error('Expected repeat rejection');}
 catch(error){await pool.query('ROLLBACK');if(!String(error.message).includes('GANPRO_BASE_OR_PARTIAL_MIGRATION'))throw error;}
 if(await snapshot()!==original)throw Error('Repeated upgrade changed data');
 console.log('96→97: original rows/columns preserved; late-failure rollback and repeat rejection verified.');
}finally{
 if(pool)await pool.end();
 if(created){await admin.query('SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname=$1',[name]);await admin.query('DROP DATABASE "'+name+'"');}
 await admin.end();
}
