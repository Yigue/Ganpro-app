'use client';
import {useEffect,useId,useRef,useState} from 'react';
import type {ActionState} from '@/lib/commands/result';
export function ActionMessage({state}:{state:ActionState}){
 const reference=useRef<HTMLDivElement>(null);
 const descriptionId=useId();
 const [labels,setLabels]=useState<Record<string,string>>({});
 useEffect(()=>{
  const form=reference.current?.closest('form');
  if(!form)return;
  form.querySelectorAll('[aria-invalid="true"]').forEach(control=>control.removeAttribute('aria-invalid'));
  const next:Record<string,string>={};
  for(const name of Object.keys(state.fieldErrors??{})){
   const control=form.elements.namedItem(name);
   if(control instanceof HTMLInputElement||control instanceof HTMLSelectElement||control instanceof HTMLTextAreaElement){
    next[name]=control.labels?.[0]?.textContent??'Dato de la operación';
    control.setAttribute('aria-invalid','true');
    control.setAttribute('aria-describedby',descriptionId);
   }
  }
  setLabels(next);
  if(state.error)form.querySelector<HTMLElement>('[aria-invalid="true"]')?.focus();
 },[state,descriptionId]);
 if(state.error)return <div ref={reference} id={descriptionId} tabIndex={-1} role="alert" className="text-sm text-danger">
  <p>{state.error}</p>
  {state.fieldErrors&&<ul>{Object.entries(state.fieldErrors).map(([name,values])=><li key={name}>{labels[name]??'Revisá el formulario'} — {values.join(' ')}</li>)}</ul>}
  {state.requestId&&<p className="text-xs">Referencia {state.requestId}</p>}
 </div>;
 return state.message?<div role="status" className="break-words text-sm text-success">
  <p>{state.message}</p>{state.href&&<a className="underline" href={state.href}>Ver resultado</a>}
 </div>:null;
}
