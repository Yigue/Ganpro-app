'use client';
import {compensateDocuments,liquidateSale,reverseCompensation,applyRetention} from '@/app/(dashboard)/finanzas/liquidation-actions';
import {FormDialog} from '@/components/ui/form-dialog';
import {Field,Input,Select} from '@/components/ui/input';
import {Section} from '@/components/ui/section';
import {businessToday} from '@/lib/calc/business-date';
import {fmtDate} from '@/lib/calc/format';
import type {LedgerSnapshot} from '@/lib/db/ledger-types';
import {money} from './money';
export function Liquidations({data,editable}:{data:LedgerSnapshot;editable:boolean}){
 const pending=data.documentos.filter(doc=>Number(doc.pendiente)>0);
 const credits=data.compensaciones.filter(row=>row.tipo==='RETENCION'&&!row.anulado_en).map(row=>({...row,
  saldo:Number(row.monto)-data.compensaciones.filter(use=>use.retencion_id===row.id&&!use.anulado_en).reduce((sum,use)=>sum+Number(use.monto),0),
 }));
 const date=<Field label="Fecha efectiva"><Input name="fecha" type="date" defaultValue={businessToday()} max={businessToday()} required/></Field>;
 const reason=<Field label="Motivo / autorización"><Input name="motivo" maxLength={2000} required/></Field>;
 const amount=<Field label="Importe a descontar (ARS)"><Input name="monto" type="number" min="0.01" step="0.01" required/></Field>;
 const documents=(name:string,label:string,type:'GASTO'|'INGRESO',sale=false)=><Field label={label}><Select name={name} required><option value="">Elegir…</option>{pending.filter(doc=>doc.tipo===type&&(!sale||doc.categoria==='VENTA')).map(doc=><option key={doc.id} value={doc.id}>{doc.descripcion??doc.categoria} · {doc.contraparte} · saldo {money(doc.pendiente)}</option>)}</Select></Field>;
 return <Section title="Liquidaciones y compensaciones" description="Deducciones documentadas que cancelan saldos sin mover caja. El cobro neto se registra por separado.">
  {editable&&<div className="flex flex-wrap gap-3">
   <FormDialog title="Agregar deducción a una venta" trigger="Liquidar venta" action={liquidateSale}>
    {documents('movimiento_id','Venta pendiente','INGRESO',true)}
    <Field label="Tratamiento"><Select name="tipo"><option value="COSTO">Gasto comercial descontado</option><option value="RETENCION">Retención: crédito fiscal por recuperar</option></Select></Field>
    <Field label="Concepto de liquidación"><Select name="categoria"><option value="COMISION">Comisión</option><option value="FLETE">Flete</option><option value="IMPUESTOS">Impuestos</option><option value="OTRO">Otro</option></Select></Field>
    <Field label="Descripción"><Input name="concepto" maxLength={300} required/></Field>
    <Field label="Liquidación / certificado de respaldo"><Input name="comprobante" maxLength={200} required/></Field>
    {amount}{date}{reason}<p>El gasto se crea y compensa en una transacción. La retención conserva el crédito a favor y no se presenta como gasto ni como efectivo recibido. Si el gasto ya existe, usá Compensar comprobantes.</p>
   </FormDialog>
   <FormDialog title="Compensar comprobantes existentes" trigger="Compensar comprobantes" triggerVariant="outline" action={compensateDocuments}>
    {documents('ingreso_id','Ingreso pendiente','INGRESO')}{documents('gasto_id','Gasto pendiente','GASTO')}{amount}{date}{reason}
    <p>No crea otro gasto ni un asiento de caja. Indicá la autorización que respalda la cancelación de ambas obligaciones.</p>
   </FormDialog>
   <FormDialog title="Aplicar retención a impuestos" trigger="Aplicar crédito retenido" triggerVariant="outline" action={applyRetention} disabled={!credits.some(row=>row.saldo>0)}>
    <Field label="Crédito fiscal disponible"><Select name="retencion_id" required><option value="">Elegir certificado…</option>{credits.filter(row=>row.saldo>0).map(row=><option key={row.id} value={row.id}>{row.comprobante} · disponible {money(String(row.saldo))}</option>)}</Select></Field>
    <Field label="Obligación fiscal registrada"><Select name="gasto_id" required><option value="">Elegir impuesto…</option>{pending.filter(row=>row.tipo==='GASTO'&&row.categoria==='IMPUESTOS').map(row=><option key={row.id} value={row.id}>{row.descripcion??row.categoria} · {money(row.pendiente)}</option>)}</Select></Field>
    {amount}{date}{reason}<p>Registrá primero el impuesto devengado. Esta aplicación cancela parte de esa obligación con el certificado; no crea un pago ni vuelve a descontar la venta.</p>
   </FormDialog>
  </div>}
  {data.compensaciones.map(row=><div id={"compensacion-"+row.id} key={row.id} className="mt-3 rounded border p-3 text-sm">
   <p className="font-medium">{row.concepto} · {money(row.monto)} · {row.tipo==='RETENCION'?'Crédito retenido':row.tipo==='APLICACION_RETENCION'?'Crédito aplicado a impuestos':'Compensación de gasto'}</p>
   {row.tipo==='RETENCION'&&!row.anulado_en&&<p>Disponible para impuestos: {money(String(credits.find(credit=>credit.id===row.id)?.saldo??0))}</p>}
   <p>{fmtDate(row.fecha)} · respaldo {row.comprobante} · {row.motivo}{row.anulado_en?` · Revertida ${fmtDate(row.anulado_en)}`:''}</p>
   {editable&&!row.anulado_en&&<FormDialog title="Revertir compensación" trigger="Revertir deducción" triggerVariant="outline" action={reverseCompensation}>
    <input type="hidden" name="id" value={row.id}/>{date}{reason}<p>Reabre los saldos. El gasto original se conserva y puede anularse por separado si corresponde.</p>
   </FormDialog>}
  </div>)}
  {!data.compensaciones.length&&<p className="mt-3 text-sm text-muted-foreground">Sin deducciones registradas al corte.</p>}
 </Section>;
}
