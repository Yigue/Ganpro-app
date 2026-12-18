'use client';
import {useId,useState} from 'react';
import {Field,Input} from '@/components/ui/input';
interface Party{id:string;nombre:string}
export function CounterpartyField({parties=[],required=false}:{parties?:Party[];required?:boolean}){
 const [name,setName]=useState('');
 const list=useId();
 const selected=parties.find(p=>p.nombre.toLocaleLowerCase()===name.trim().toLocaleLowerCase());
 return <>
  <Field label="Cliente / proveedor"><Input name="contraparte" list={list} required={required} value={name} onChange={event=>setName(event.target.value)}/></Field>
  <datalist id={list}>{parties.map(p=><option key={p.id} value={p.nombre}/>)}</datalist>
  <input type="hidden" name="tercero_id" value={selected?.id??''}/>
 </>;
}
