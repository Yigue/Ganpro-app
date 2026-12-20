import {beforeEach,afterAll,it,expect} from 'vitest';
import {createHash} from 'node:crypto';
import {pool,fixture,ADMIN,asRole} from './fixtures';
beforeEach(fixture);afterAll(()=>pool.end());
it('revokes explicit anonymous grants and keeps internal helpers private for signed-in users',async()=>{
 const publicAccess=(await pool.query("SELECT count(*)::int n FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND starts_with(p.proname,'ganpro_') AND has_function_privilege('anon',p.oid,'EXECUTE')")).rows[0].n;
 expect(publicAccess).toBe(0);
 await expect(asRole(ADMIN,client=>client.query("SELECT ganpro_finance_document('{}')"))).rejects.toThrow('permission denied');
 expect((await asRole(ADMIN,async client=>(await client.query('SELECT ganpro_v1_capabilities() data')).rows[0].data)).version).toBe(96);
});
it('registers a device when pgcrypto is installed in the managed extensions schema',async()=>{
 const client=await pool.connect();
 try{
  await client.query('BEGIN');await client.query('CREATE SCHEMA IF NOT EXISTS extensions');
  const location=(await client.query("SELECT n.nspname FROM pg_extension e JOIN pg_namespace n ON n.oid=e.extnamespace WHERE e.extname='pgcrypto'")).rows[0].nspname;
  if(location!=='extensions')await client.query('ALTER EXTENSION pgcrypto SET SCHEMA extensions');
  await client.query('SET LOCAL ROLE authenticated');
  await client.query("SELECT set_config('request.jwt.claims',$1,true)",[JSON.stringify({sub:ADMIN,role:'authenticated'})]);
  const device=(await client.query("SELECT ganpro_device_register($1,'Teléfono') data",[ADMIN])).rows[0].data;
  expect(device.token).toMatch(/^[a-f0-9]{64}$/);
 }finally{await client.query('ROLLBACK');client.release();}
});
it('limits device exchange to the server even when another role knows a valid device hash',async()=>{
 const device=await asRole(ADMIN,async client=>(await client.query("SELECT ganpro_device_register($1,'Teléfono') data",[ADMIN])).rows[0].data);
 const hash=createHash('sha256').update(device.token).digest('hex');
 await expect(asRole(ADMIN,client=>client.query("SELECT ganpro_device_exchange($1,'ping')",[hash]))).rejects.toThrow('permission denied');
 const ping=await asRole(null,async client=>(await client.query("SELECT ganpro_device_exchange($1,'ping') data",[hash])).rows[0].data,'service_role');
 expect(ping.ok).toBe(true);
});
