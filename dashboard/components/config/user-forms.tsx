'use client';
import { cambiarRol,setAdmission } from '@/app/(dashboard)/config/actions';
import { useAccion,FormDialog } from '@/components/ui/form-dialog';
import { Table,TBody,TD,TH,THead,TR } from '@/components/ui/table';
import type { Perfil } from '@/lib/db/types';
function RolSelect({ perfil, esYo }: { perfil: Perfil; esYo: boolean }) {
  const [, action, pending] = useAccion(cambiarRol);
  return (
    <form action={action}>
      <input type="hidden" name="id" value={perfil.id} />
      <select
        name="rol"
        defaultValue={perfil.rol}
        disabled={pending || esYo}
        onChange={(e) => e.currentTarget.form?.requestSubmit()}
        className="rounded-md border bg-card px-2 py-1 text-sm"
        aria-label="Rol"
      >
        <option value="admin">Administración</option>
        <option value="campo">Encargado de campo</option>
        <option value="asesor">Asesor (lectura)</option>
      </select>
      {perfil.aprobado === false && <button className="ml-2 underline" disabled={pending}>Aprobar acceso</button>}
    </form>
  );
}

export function UsuariosTable({ perfiles, yo, editable }: { perfiles: Perfil[]; yo: string; editable: boolean }) {
  return (
    <Table>
      <THead>
        <tr>
          <TH>Nombre</TH>
          <TH>Email</TH>
          <TH>Rol</TH>
        </tr>
      </THead>
      <TBody>
        {perfiles.map((p) => (
          <TR key={p.id}>
            <TD className="font-medium">{p.nombre ?? '—'}{p.aprobado === false ? ' · Pendiente de aprobación' : ''}</TD>
            <TD className="text-muted-foreground">{p.email}</TD>
            <TD>{editable ? <div className="flex flex-wrap gap-2">
              <RolSelect perfil={p} esYo={p.id === yo} />
              {p.id!==yo&&<FormDialog title="Actualizar acceso al establecimiento" trigger={p.aprobado===false?'Aprobar':'Suspender acceso'} action={setAdmission}>
                <input type="hidden" name="id" value={p.id}/><input type="hidden" name="aprobado" value={p.aprobado===false?'true':'false'}/>
                <p>{p.nombre??p.email} · {p.aprobado===false?'Autorizar esta cuenta para consultar según su rol.':'El acceso web y las nuevas confirmaciones de sus teléfonos quedan suspendidos.'}</p>
              </FormDialog>}
            </div> : p.rol}</TD>
          </TR>
        ))}
      </TBody>
    </Table>
  );
}
