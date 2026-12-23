// Local browser harness only: never reuse this credential or expose the server outside loopback.
import {createHmac} from 'node:crypto';
import {spawn} from 'node:child_process';
const url=new URL(process.env.GANPRO_TEST_DATABASE_URL??'');
if(!['127.0.0.1','localhost'].includes(url.hostname)||!url.pathname.endsWith('_tests'))throw new Error('Dedicated local _tests database required');
const header=Buffer.from(JSON.stringify({alg:'HS256',typ:'JWT'})).toString('base64url');
const body=Buffer.from(JSON.stringify({role:'service_role',exp:Math.floor(Date.now()/1000)+86400})).toString('base64url');
const data=header+'.'+body;
const token=data+'.'+createHmac('sha256','ganpro_local_only_jwt_secret_32_characters').update(data).digest('base64url');
const child=spawn('npm',['run','start','--','-p','3005','-H','127.0.0.1'],{
 stdio:'inherit',env:{...process.env,NEXT_PUBLIC_SUPABASE_URL:'http://127.0.0.1:55442',NEXT_PUBLIC_SUPABASE_ANON_KEY:'local-anon-key',SUPABASE_SERVICE_ROLE_KEY:token},
});
for(const signal of ['SIGTERM','SIGINT'])process.on(signal,()=>child.kill(signal));
child.on('exit',code=>process.exit(code??1));
