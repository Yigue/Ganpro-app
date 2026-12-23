'use client';
import {saveCounterparty} from '@/app/(dashboard)/finanzas/company-actions';
import {FormDialog} from '@/components/ui/form-dialog';
import {Field,Input,Textarea} from '@/components/ui/input';
import {Section} from '@/components/ui/section';
export interface Counterparty{id:string;nombre:string;documento:string|null;contacto:string|null;notas:string|null;server_updated_at:number}
export function Counterparties({rows,editable}:{rows:Counterparty[];editable:boolean}){
 return <Section title="Clientes y proveedores" description="Una misma persona o empresa puede participar como cliente y proveedor.">
  {editable&&<FormDialog title="Cliente / proveedor" trigger="Crear cliente / proveedor" action={saveCounterparty}>
   <PartyFields/>
  </FormDialog>}
  {rows.map(row=><div id={'tercero-'+row.id} key={row.id} className="flex flex-wrap justify-between gap-3 border-b py-3">
   <div><p className="font-medium">{row.nombre}</p><p>{row.documento} · {row.contacto}</p><p>{row.notas}</p></div>
   {editable&&<FormDialog title={'Editar '+row.nombre} trigger="Editar" action={saveCounterparty}>
    <input name="id" type="hidden" value={row.id}/><input name="expected_version" type="hidden" value={row.server_updated_at}/><PartyFields row={row}/>
   </FormDialog>}
  </div>)}
 </Section>;
}
function PartyFields({row}:{row?:Counterparty}){
 return <>
  <Field label="Nombre"><Input name="nombre" defaultValue={row?.nombre} maxLength={200} required/></Field>
  <Field label="Documento / CUIT"><Input name="documento" defaultValue={row?.documento??''} maxLength={100}/></Field>
  <Field label="Contacto"><Input name="contacto" defaultValue={row?.contacto??''} maxLength={300}/></Field>
  <Field label="Notas"><Textarea name="notas" defaultValue={row?.notas??''} maxLength={2000}/></Field>
 </>;
}
