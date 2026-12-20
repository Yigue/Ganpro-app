'use client';
import {useState} from 'react';
import {reversePhysicalMovement} from '@/app/(dashboard)/stock/correction-actions';
import {FormDialog} from '@/components/ui/form-dialog';
import {Field,Select} from '@/components/ui/input';
import {CorrectionFields} from './correction-fields';
import type {Animal,Evento,AnimalMovement} from '@/lib/db/types';
import type {PhysicalCorrection} from '@/lib/stock/corrections';
import {fmtDate,fmtARS,fmtNum} from '@/lib/calc/format';
export function PhysicalCorrections({animal,events,moves,corrections}:{animal:Animal;events:Evento[];moves:AnimalMovement[];corrections:PhysicalCorrection[]}){
 const sources=[
  ...events.filter(event=>['MUERTE','NACIMIENTO'].includes(event.tipo)&&!corrections.some(row=>row.referencia==='evento:'+event.id)).map(event=>({key:'EVENTO:'+event.id,id:event.id,origen:'EVENTO',version:event.server_updated_at,label:event.tipo+' · '+fmtDate(event.timestamp)})),
  ...moves.filter(move=>!corrections.some(row=>row.referencia==='traslado:'+move.id)).map(move=>({key:'TRASLADO:'+move.id,id:move.id,origen:'TRASLADO',version:move.server_updated_at,label:'TRASLADO · '+fmtDate(move.fecha)})),
 ];
 const [selected,setSelected]=useState(sources[0]?.key??'');
 const current=sources.find(source=>source.key===selected)??sources[0];
 return <div className="space-y-3">
  {current&&<FormDialog title="Corregir nacimiento, muerte o traslado" trigger="Corregir hecho de stock" triggerVariant="outline" action={reversePhysicalMovement}>
   <Field label="Hecho original"><Select value={current.key} onChange={event=>setSelected(event.target.value)} required>{sources.map(source=><option key={source.key} value={source.key}>{source.label}</option>)}</Select></Field>
   <input type="hidden" name="id" value={current.id}/><input type="hidden" name="origen" value={current.origen}/>
   <input type="hidden" name="expected_version" value={current.version}/><input type="hidden" name="animal_version" value={animal.server_updated_at}/>
   <CorrectionFields/><p>Administración corrige sólo hechos sin operaciones posteriores y en períodos abiertos. Compra/venta se corrigen desde Finanzas; un parto se corrige completo desde Reproducción.</p>
   <p>Las fichas y eventos se conservan. Una alta anulada queda fuera del stock activo y mantiene su identidad reservada para revisión.</p>
  </FormDialog>}
  {corrections.map(row=><p key={row.id} className="rounded border p-3 text-sm">{fmtDate(row.fecha)} · corrección de {row.tipo} · {row.motivo} · kilos {row.kg_ajuste==null?'sin respaldo':fmtNum(Number(row.kg_ajuste))} · valor {row.valor_ajuste==null?'sin respaldo':fmtARS(Number(row.valor_ajuste))}</p>)}
 </div>;
}
