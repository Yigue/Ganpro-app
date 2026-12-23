'use client';
import {registerDevice,revokeDevice} from '@/app/(dashboard)/config/device-actions';
import {FormDialog, useAccion, ActionMessage} from '@/components/ui/form-dialog';
import {Field,Input,Select} from '@/components/ui/input';
import {Button} from '@/components/ui/button';
import type {Perfil} from '@/lib/db/types';
interface Device {id:string;nombre:string;usuario_id:string;revocado_en:number|null}
export function Devices({users,devices}:{users:Perfil[];devices:Device[]}) {
 const [state,action,pending]=useAccion(registerDevice);
 return <div className="space-y-4">
  <p>Autorizá cada teléfono a nombre de su operador. Copiá la URL una vez en Ajustes del teléfono.</p>
  <form action={action} className="flex flex-wrap gap-2">
   <Field label="Operador"><Select name="usuario_id" required>{users.filter(p=>p.aprobado!==false&&p.rol!=='asesor').map(p=><option key={p.id} value={p.id}>{p.nombre??p.email}</option>)}</Select></Field>
   <Field label="Nombre del teléfono"><Input name="nombre" maxLength={120} required/></Field>
   <Button disabled={pending}>Autorizar teléfono</Button><ActionMessage state={state}/>
  </form>
  {devices.map(device=><div key={device.id} className="flex flex-wrap items-center justify-between gap-2 border-b py-2">
   <p>{device.nombre} · {device.revocado_en?'Revocado':'Autorizado'}</p>
   {!device.revocado_en&&<FormDialog title="Revocar teléfono" trigger="Revocar" action={revokeDevice}>
    <input type="hidden" name="id" value={device.id}/><p>Las capturas pendientes permanecen en el teléfono para su recuperación por el administrador.</p>
   </FormDialog>}
  </div>)}
 </div>;
}
