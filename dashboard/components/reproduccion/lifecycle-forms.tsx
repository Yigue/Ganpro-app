'use client';
import {useState} from 'react';
import {registerAcquiredPregnancy,registerBirth,saveParentage} from '@/app/(dashboard)/reproduccion/lifecycle-actions';
import {FormDialog} from '@/components/ui/form-dialog';
import {Field,Input,Select,Textarea} from '@/components/ui/input';
import {businessToday} from '@/lib/calc/business-date';
import type {Animal} from '@/lib/db/types';
import type {ManagementData} from '@/lib/management/schema';
const date=()=><Field label="Fecha del hecho"><Input name="fecha" type="date" max={businessToday()} defaultValue={businessToday()} required/></Field>;
export function ReproductiveLifecycle({animals,cycles}:{animals:Animal[];cycles:ManagementData['ciclos']}){
 const [calves,setCalves]=useState([{sexo:'',caravana:'',peso:''}]);
 const mothers=animals.filter(animal=>animal.estado==='ACTIVO'&&animal.sexo==='H'&&['Vaca','Vaquillona'].includes(animal.categoria));
 const name=(id:string)=>animals.find(animal=>animal.id===id)?.id_caravana??id;
 return <div className="my-3 flex flex-wrap gap-3">
  <FormDialog title="Registrar preñez adquirida" trigger="Preñez comprada" action={registerAcquiredPregnancy}>
   <Field label="Madre comprada"><Select name="madre_id" required><option value="">Elegir…</option>{mothers.map(animal=><option key={animal.id} value={animal.id}>{animal.visual_pendiente?'Sin caravana · ':''}{animal.id_caravana}</option>)}</Select></Field>
   {date()}<Field label="Respaldo de la compra y de la preñez"><Textarea name="notas" required maxLength={2000}/></Field>
   <p>Requiere una compra vinculada a la ficha. Se sigue el parto y destete, sin atribuir el servicio al campo ni incluirlo en su eficiencia de preñez.</p>
  </FormDialog>
  <FormDialog title="Registrar parto y crías" trigger="Parto simple / múltiple" action={registerBirth}>
   <Field label="Madre / ciclo preñado"><Select name="id" required><option value="">Elegir…</option>{cycles.filter(cycle=>cycle.estado==='PRENADA').map(cycle=><option key={cycle.id} value={cycle.id}>{name(cycle.madre_id)} · {cycle.origen==='COMPRADA'?'preñez adquirida':'servicio propio'}</option>)}</Select></Field>
   {date()}<input type="hidden" name="crias" value={JSON.stringify(calves.map(calf=>({...calf,peso:calf.peso?Number(calf.peso):undefined})))}/>
   {calves.map((calf,index)=><fieldset key={index} className="grid gap-3 rounded border p-3"><legend>Cría {index+1}</legend>
    <Field label="Caravana (opcional)"><Input value={calf.caravana} maxLength={100} onChange={event=>setCalves(rows=>rows.map((row,i)=>i===index?{...row,caravana:event.target.value}:row))}/></Field>
    <Field label="Sexo de la cría"><Select required value={calf.sexo} onChange={event=>setCalves(rows=>rows.map((row,i)=>i===index?{...row,sexo:event.target.value}:row))}><option value="">Elegir sexo…</option><option value="H">Hembra</option><option value="M">Macho</option></Select></Field>
    <Field label="Peso individual observado (opcional, kg)"><Input type="number" min="0.01" max="9999" step="0.01" value={calf.peso} onChange={event=>setCalves(rows=>rows.map((row,i)=>i===index?{...row,peso:event.target.value}:row))}/></Field>
    {calves.length>1&&<button type="button" className="underline" onClick={()=>setCalves(rows=>rows.filter((_,i)=>i!==index))}>Quitar cría {index+1}</button>}
   </fieldset>)}
   <button type="button" disabled={calves.length>=3} className="rounded border p-2" onClick={()=>setCalves(rows=>[...rows,{sexo:'',caravana:'',peso:''}])}>Agregar otra cría</button>
   <p>Todas las crías se registran juntas y conservan madre y padre conocido. Dejá vacío el peso si no hubo pesada.</p>
  </FormDialog>
 </div>;
}
export function ParentageForm({animal,animals}:{animal:Animal;animals:Animal[]}){return <FormDialog title="Revisar genealogía" trigger="Madre / padre" action={saveParentage}>
 <input type="hidden" name="id" value={animal.id}/><input type="hidden" name="expected_version" value={animal.server_updated_at}/>
 {(['H','M'] as const).map(sex=><Field key={sex} label={sex==='H'?'Madre conocida':'Padre conocido'}><Select name={sex==='H'?'madre_id':'padre_id'} defaultValue={(sex==='H'?animal.madre_id:animal.padre_id)??''}><option value="">Desconocido</option>{animals.filter(parent=>parent.sexo===sex&&parent.id!==animal.id).map(parent=><option key={parent.id} value={parent.id}>{parent.id_caravana}</option>)}</Select></Field>)}
 <Field label="Fuente del parentesco"><Textarea name="notas" maxLength={2000} required/></Field>
 <p>No exige inventar progenitores. Se rechazan parentescos circulares y fechas incompatibles conocidas.</p>
 </FormDialog>;}
