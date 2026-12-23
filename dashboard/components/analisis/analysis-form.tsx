'use client';
import {saveAnalysis} from '@/app/(dashboard)/analisis/actions';
import {FormDialog} from '@/components/ui/form-dialog';
import {Field,Input,Select,Textarea} from '@/components/ui/input';
import {businessToday} from '@/lib/calc/business-date';
import type {Lote} from '@/lib/db/types';
import type {TableMap} from '@/lib/db/types';
export function AnalysisForm({lotes,previous}:{lotes:Lote[];previous?:TableMap['investigaciones']}){
 const today=businessToday();
 const initialDate=(key:string,fallback:string)=>typeof previous?.filtros[key]==='number'?businessToday(new Date(previous.filtros[key] as number)):fallback;
 return <FormDialog title={previous?'Crear nueva versión del análisis':'Guardar análisis'} trigger={previous?'Revisar / nueva versión':'Nueva pregunta / análisis'} action={saveAnalysis}>
  {previous&&<><input type="hidden" name="parent_id" value={previous.id}/><Field label="Datos del análisis"><Select name="corte" defaultValue="CONSERVAR"><option value="CONSERVAR">Conservar el corte original y revisar conclusiones</option><option value="ACTUALIZAR">Tomar un corte nuevo con los filtros indicados</option></Select></Field></>}
  <Field label="Título"><Input name="titulo" maxLength={200} defaultValue={previous?.titulo} required/></Field>
  <Field label="Pregunta"><Textarea name="pregunta" maxLength={3000} defaultValue={previous?.pregunta} required/></Field>
  <Field label="Lote"><Select name="lote_id" defaultValue={String(previous?.filtros.lote_id??'')}><option value="">Todo el campo</option>{lotes.map(lote=><option key={lote.id} value={lote.id}>{lote.nombre}</option>)}</Select></Field>
  <Field label="Documentos desde"><Input name="desde" type="date" defaultValue={initialDate('desde',today.slice(0,4)+'-01-01')} required/></Field>
  <Field label="Documentos hasta"><Input name="hasta" type="date" defaultValue={initialDate('hasta',today)} required/></Field>
  <Field label="Método y límites"><Textarea name="metodo" maxLength={3000} defaultValue={previous?.metodo} required/></Field>
  <Field label="Supuestos"><Textarea name="supuestos" maxLength={30000} defaultValue={previous?.supuestos.descripcion}/></Field>
  <Field label="Fuentes externas (URL | título, una por línea)"><Textarea name="fuentes" maxLength={10000} defaultValue={previous?.fuentes.map(source=>source.url+' | '+source.titulo).join('\n')}/></Field>
  <Field label="Conclusión"><Textarea name="conclusion" maxLength={5000} defaultValue={previous?.conclusion??''}/></Field>
  <p>Se guardan existencias actuales, precios, documentos del período, antecedentes de peso, tesorería y fuentes de manejo. Los lotes indican pertenencia actual. Las fuentes y los supuestos quedan vinculados al corte.</p>
 </FormDialog>;
}
