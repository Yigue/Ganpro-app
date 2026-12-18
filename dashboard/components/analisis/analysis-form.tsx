'use client';
import {saveAnalysis} from '@/app/(dashboard)/analisis/actions';
import {FormDialog} from '@/components/ui/form-dialog';
import {Field,Input,Select,Textarea} from '@/components/ui/input';
import {businessToday} from '@/lib/calc/business-date';
import type {Lote} from '@/lib/db/types';
export function AnalysisForm({lotes}:{lotes:Lote[]}){
 const today=businessToday();
 return <FormDialog title="Guardar análisis" trigger="Nueva pregunta / análisis" action={saveAnalysis}>
  <Field label="Título"><Input name="titulo" maxLength={200} required/></Field>
  <Field label="Pregunta"><Textarea name="pregunta" maxLength={3000} required/></Field>
  <Field label="Lote"><Select name="lote_id"><option value="">Todo el campo</option>{lotes.map(lote=><option key={lote.id} value={lote.id}>{lote.nombre}</option>)}</Select></Field>
  <Field label="Documentos desde"><Input name="desde" type="date" defaultValue={today.slice(0,4)+'-01-01'} required/></Field>
  <Field label="Documentos hasta"><Input name="hasta" type="date" defaultValue={today} required/></Field>
  <Field label="Método y límites"><Textarea name="metodo" maxLength={3000} required/></Field>
  <Field label="Supuestos"><Textarea name="supuestos" maxLength={30000}/></Field>
  <Field label="Fuentes externas (URL | título, una por línea)"><Textarea name="fuentes" maxLength={10000}/></Field>
  <Field label="Conclusión"><Textarea name="conclusion" maxLength={5000}/></Field>
  <p>Se guardan las existencias actuales, precios disponibles y documentos del período. Las fuentes y los supuestos quedan vinculados al corte.</p>
 </FormDialog>;
}
