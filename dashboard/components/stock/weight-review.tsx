'use client';
import {useState} from 'react';
import {reviewWeight} from '@/app/(dashboard)/stock/actions';
import {FormDialog} from '@/components/ui/form-dialog';
import {Field,Select,Textarea} from '@/components/ui/input';
import type {Evento} from '@/lib/db/types';
import {fmtDate,fmtNum} from '@/lib/calc/format';
export function WeightReview({events}:{events:Evento[]}){
 const weights=events.filter(event=>['PESO_ORIGEN_PENDIENTE','PESO_ESTIMADO','PESAJE'].includes(event.tipo)&&event.valor!=null);
 const [selected,setSelected]=useState(weights[0]?.id??'');
 const current=weights.find(event=>event.id===selected);
 if(!current)return null;
 return <FormDialog title="Revisar procedencia de una pesada" trigger="Revisar origen del peso" action={reviewWeight}>
  <Field label="Registro de peso"><Select name="id" required value={selected} onChange={event=>setSelected(event.target.value)}>
   {weights.map(event=><option key={event.id} value={event.id}>{fmtDate(event.timestamp)} · {fmtNum(event.valor)} kg · {event.origen_peso??'Sin procedencia'}</option>)}
  </Select></Field>
  <input type="hidden" name="expected_version" value={current.server_updated_at??0}/>
  <Field label="Origen confirmado"><Select name="origen" defaultValue="" required><option value="">Elegir según el respaldo…</option><option value="INDIVIDUAL">Pesada individual observada</option><option value="ESTIMADO">Estimación por animal</option><option value="COLECTIVO">Peso colectivo distribuido</option></Select></Field>
  <Field label="Respaldo y motivo de la revisión"><Textarea name="motivo" maxLength={1000} required/></Field>
  <p>La fecha y el valor originales se conservan. La GDP utiliza las pesadas individuales.</p>
 </FormDialog>;
}
