'use client';
import {saveReview} from '@/app/(dashboard)/config/operacion/actions';
import {reviewWeight} from '@/app/(dashboard)/stock/actions';
import {FormDialog} from '@/components/ui/form-dialog';
import {Field,Select,Textarea} from '@/components/ui/input';
import type {Perfil} from '@/lib/db/types';
import type {OperationsStatus} from '@/lib/operations/status';
export function OperationalReview({record,review,users,resolved=false}:{resolved?:boolean;record:OperationsStatus['filas'][number];review?:OperationsStatus['revisiones'][number];users:Perfil[]}){
 return <div className="mt-2 flex flex-wrap gap-2">
  <FormDialog title="Asignar y seguir conciliación" trigger={review?'Actualizar revisión':'Asignar revisión'} triggerVariant="outline" action={saveReview}>
   <input type="hidden" name="tipo" value={record.tipo}/><input type="hidden" name="registro_id" value={record.id}/>
   {review&&<input type="hidden" name="expected_version" value={review.version}/>}
   <Field label="Responsable"><Select name="responsable_id" defaultValue={review?.responsable_id} required>{users.filter(user=>user.aprobado&&user.rol!=='asesor').map(user=><option key={user.id} value={user.id}>{user.nombre??user.email}</option>)}</Select></Field>
   <Field label="Estado de revisión"><Select name="estado" defaultValue={review?.estado??'ABIERTA'}><option value="ABIERTA">Abierta</option><option value="EN_REVISION">En revisión</option><option value="CONCILIADA">Conciliada (requiere corregir el dato)</option></Select></Field>
   <Field label="Respaldo, diferencias y próximo paso"><Textarea name="notas" defaultValue={review?.notas} maxLength={3000} required/></Field>
   <p>Asignar la tarea no altera animales, pesos ni caja. No se permite cerrar una diferencia que sigue presente en los datos.</p>
  </FormDialog>
  {!resolved&&record.tipo==='PESO'&&!record.detalle.startsWith('PESAJE_INCOMPLETO')&&<FormDialog title="Confirmar procedencia del peso" trigger="Revisar peso" action={reviewWeight}>
   <input type="hidden" name="id" value={record.id}/><input type="hidden" name="expected_version" value={record.expected_version}/>
   <p>{record.identificacion} · {record.detalle}</p>
   <Field label="Procedencia respaldada"><Select name="origen" defaultValue="" required><option value="">Elegir según el respaldo…</option><option value="INDIVIDUAL">Pesada individual observada</option><option value="COLECTIVO">Promedio de peso colectivo</option><option value="ESTIMADO">Estimado</option></Select></Field>
   <Field label="Fuente y motivo"><Textarea name="motivo" maxLength={1000} required/></Field>
   <p>Conserva el valor y la fecha. Clasificá sólo con respaldo; no se convierte el histórico completo a pesadas individuales.</p>
  </FormDialog>}
 </div>;
}
