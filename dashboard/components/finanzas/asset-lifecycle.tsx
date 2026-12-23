'use client';
import {purchaseAsset,revalueAsset,disposeAsset,reverseAsset,cancelAsset} from '@/app/(dashboard)/finanzas/asset-actions';
import {FormDialog} from '@/components/ui/form-dialog';
import {Field,Input,Select,Textarea} from '@/components/ui/input';
import {businessToday} from '@/lib/calc/business-date';
import type {CompanyAsset} from '@/lib/calc/assets';
import type {AssetEvent} from '@/lib/finance/asset-lifecycle';
import {fmtARS,fmtDate} from '@/lib/calc/format';
import {AssetPolicy} from './asset-policy';
type Party={id:string;nombre:string};
const date=()=><Field label="Fecha efectiva"><Input name="fecha" type="date" defaultValue={businessToday()} max={businessToday()} required/></Field>;
const due=()=><Field label="Vencimiento"><Input name="vencimiento" type="date" defaultValue={businessToday()} required/></Field>;
const source=()=><Field label="Comprobante de respaldo"><Input name="comprobante" required maxLength={200}/></Field>;
const parties=(rows:Party[])=><Field label="Cliente / proveedor"><Select name="tercero_id"><option value="">Elegir…</option>{rows.map(p=><option key={p.id} value={p.id}>{p.nombre}</option>)}</Select></Field>;
export function AssetPurchase({rows}:{rows:Party[]}){return <FormDialog title="Comprar activo" trigger="Comprar activo" action={purchaseAsset}>
 <Field label="Nombre del activo"><Input name="nombre" maxLength={200} required/></Field>
 {date()}{due()}{parties(rows)}{source()}<AssetPolicy/>
 <p>Crea el activo y la obligación de pago juntos. La compra es capital patrimonial, no un gasto operativo. Registrá el pago desde Finanzas.</p>
 </FormDialog>;}
export function AssetActions({asset,events,rows}:{asset:CompanyAsset;events:AssetEvent[];rows:Party[]}){
 const history=events.filter(event=>event.activo_id===asset.id).sort((a,b)=>b.fecha-a.fecha);
 const live=history.filter(event=>!event.anulado_en),last=live[0];
 const identity=<><input type="hidden" name="id" value={asset.id}/><input type="hidden" name="expected_version" value={asset.server_updated_at}/></>;
 return <>
 <div className="mt-2 flex flex-wrap gap-2">
 {!live.some(event=>event.tipo!=='REVALUACION')&&<>
  <FormDialog title="Revaluar activo" trigger="Revaluar" triggerVariant="outline" action={revalueAsset}>
   {identity}<AssetPolicy/><p>La nueva política rige desde el inicio del mes elegido, posterior a los hechos del activo y dentro de un período abierto. La diferencia no crea caja ni ingreso operativo.</p>
  </FormDialog>
  <FormDialog title="Vender o dar de baja activo" trigger="Venta / baja" triggerVariant="outline" action={disposeAsset}>
   {identity}<Field label="Operación"><Select name="tipo"><option value="VENTA">Venta</option><option value="BAJA">Baja sin venta</option></Select></Field>
   {date()}{due()}{parties(rows)}{source()}
   <Field label="Precio de venta (cero para baja)"><Input name="monto" type="number" step="0.01" min="0" required/></Field>
   <Field label="Motivo"><Textarea name="notas" maxLength={2000} required/></Field>
   <p>Se detiene la amortización y se calcula el resultado frente al valor de libro. La venta genera una obligación por cobrar; registrá el cobro por separado.</p>
  </FormDialog>
 </>}
 {!last&&<FormDialog title="Anular incorporación del activo" trigger="Anular incorporación" triggerVariant="outline" action={cancelAsset}>
  {identity}{date()}<Field label="Motivo de anulación"><Textarea name="motivo" maxLength={2000} required/></Field>
  <p>Requiere todos los hechos y pagos revertidos, y el período original abierto. No borra la ficha ni genera una devolución de dinero ficticia.</p>
 </FormDialog>}
 {last&&<FormDialog title="Revertir último hecho del activo" trigger="Revertir último hecho" triggerVariant="outline" action={reverseAsset}>
  <input type="hidden" name="id" value={last.id}/><input type="hidden" name="expected_version" value={asset.server_updated_at}/>{date()}
  <Field label="Motivo de corrección"><Textarea name="motivo" maxLength={2000} required/></Field>
  <p>Requiere períodos abiertos y los cobros de la venta revertidos. Conserva todas las versiones y su respaldo.</p>
 </FormDialog>}
 </div>
 <details className="mt-2 text-sm"><summary className="cursor-pointer underline">Historial patrimonial ({history.length})</summary>{history.map(event=><p key={event.id}>{fmtDate(event.fecha)} · {event.tipo} · valor de libro {fmtARS(Number(event.valor_libro))} · diferencia / importe {fmtARS(Number(event.importe))} · resultado {fmtARS(Number(event.resultado))}{event.anulado_en?' · Revertido':''} · {event.notas}</p>)}</details>
 </>;
}
