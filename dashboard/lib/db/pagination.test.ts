import {beforeEach,it,expect,vi} from 'vitest';
const state=vi.hoisted(()=>({rows:[] as {id:string;fecha:number}[],cursors:[] as string[],insert:false,ignoreCursor:false}));
vi.mock('server-only',()=>({}));
vi.mock('@/lib/supabase/server',()=>({createClient:async()=>({from:()=>{
 let cursor='';
 const query={
  select:()=>query,order:()=>query,
  gt:(_column:string,value:string)=>{cursor=value;state.cursors.push(value);return query;},
  range:async()=>{
   const data=state.rows.filter(row=>state.ignoreCursor||row.id>cursor).sort((a,b)=>a.id.localeCompare(b.id)).slice(0,1000);
   if(state.insert){state.insert=false;state.rows.push({id:'1000a',fecha:1});}
   return {data,error:null};
  },
 };
 return query;
}})}));
import {selectAll} from './client';
beforeEach(()=>{state.rows=Array.from({length:1005},(_,index)=>({id:String(index+1).padStart(4,'0'),fecha:1}));state.cursors=[];state.insert=false;state.ignoreCursor=false;});
it('pages more than 1000 identical dates by unique ID including a later concurrent insertion',async()=>{
 state.insert=true;
 const rows=await selectAll('movimientos_financieros',{order:'fecha'});
 expect(rows).toHaveLength(1006);expect(new Set(rows.map(row=>row.id)).size).toBe(1006);
 expect(state.cursors).toEqual(['1000']);expect(rows.some(row=>row.id==='1000a')).toBe(true);
});
it('fails safely instead of looping when the provider repeats the same full page',async()=>{
 state.ignoreCursor=true;
 await expect(selectAll('movimientos_financieros')).rejects.toThrow('DEPENDENCY_FAILURE');
});
