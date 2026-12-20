'use client';
import {useState} from 'react';
import {reviewOpening,discardInvalidWeight,reviewRecipients} from '@/app/(dashboard)/config/operacion/reconciliation-actions';
import {FormDialog} from '@/components/ui/form-dialog';
import {Field,Input,Textarea} from '@/components/ui/input';
import {AnimalPicker} from '@/components/movimientos/animal-picker';
import {businessToday} from '@/lib/calc/business-date';
import type {OperationsStatus} from '@/lib/operations/status';
import type {Animal,Lote} from '@/lib/db/types';
export function HistoricalReview({record,animals,lotes}:{record:OperationsStatus['filas'][number];animals:Animal[];lotes:Lote[]}){
 const [selected,setSelected]=useState<string[]>([]);
 const identity=<><input type="hidden" name="id" value={record.id}/><input type="hidden" name="expected_version" value={record.expected_version}/></>;
 const evidence=<Field label="Documento o fuente que respalda la revisión"><Textarea name="motivo" maxLength={1000} required/></Field>;
 if(record.tipo==='ALTA')return <FormDialog title="Confirmar existencia inicial histórica" trigger="Respaldar stock inicial" action={reviewOpening}>
  {identity}<p>{record.identificacion} · No se registrará una compra ni un nacimiento.</p>
  <Field label="Fecha de existencia inicial respaldada"><Input name="fecha" type="date" max={businessToday()} required/></Field>{evidence}
  <p>Usá la primera fecha conocida y respaldada, anterior o igual a los hechos registrados. No modifica períodos cerrados ni crea una obligación o un pago.</p>
 </FormDialog>;
 if(record.tipo==='PESO'&&record.detalle.startsWith('PESAJE_INCOMPLETO'))return <FormDialog title="Descartar un registro de peso inválido" trigger="Revisar peso inválido" action={discardInvalidWeight}>
  {identity}<p>{record.identificacion} · {record.detalle}</p>{evidence}
  <p>Conserva el valor, la fecha y la identidad; lo marca como descartado del análisis. Si hace falta una nueva medición, registrá una pesada real por separado.</p>
 </FormDialog>;
 if(record.tipo!=='SANIDAD')return null;
 return <FormDialog title="Fijar destinatarios sanitarios históricos" trigger="Revisar destinatarios" action={reviewRecipients}>
  {identity}<AnimalPicker animals={animals} lotes={lotes} selected={selected} onChange={setSelected} historical/>{evidence}
  <p>Se incluyen fichas vendidas o muertas para reconstruir el hecho real. Los filtros usan la categoría y lote actuales: la pertenencia en la fecha de aplicación se valida en el servidor.</p>
  <p>La revisión no aplica otra dosis, no consume insumos ni cambia la fecha, retiro, responsable o costo original.</p>
 </FormDialog>;
}
