'use client';
import {openAsset} from '@/app/(dashboard)/finanzas/company-actions';
import {FormDialog} from '@/components/ui/form-dialog';
import {Field,Input,Textarea} from '@/components/ui/input';
import {Section} from '@/components/ui/section';
import {fmtARS} from '@/lib/calc/format';
import type {CompanyAsset} from '@/lib/calc/assets';
import {businessToday} from '@/lib/calc/business-date';
export function Assets({assets,editable}:{assets:CompanyAsset[];editable:boolean}){
 return <Section title="Activos de apertura y amortizaciones" description="Política mensual declarada para activos ya incorporados a la empresa.">
  {editable&&<FormDialog title="Incorporar activo de apertura" trigger="Registrar activo existente" action={openAsset}>
   <Field label="Activo"><Input name="nombre" required maxLength={200}/></Field>
   <Field label="Valor de apertura (ARS)"><Input name="valor_origen" type="number" step="0.01" min="0.01" required/></Field>
   <Field label="Valor residual (ARS)"><Input name="valor_residual" type="number" step="0.01" min="0" defaultValue="0" required/></Field>
   <Field label="Vida útil restante (meses)"><Input name="vida_util_meses" type="number" step="1" min="1" max="1200" required/></Field>
   <Field label="Primer mes a amortizar"><Input name="primer_mes" type="month" defaultValue={businessToday().slice(0,7)} required/></Field>
   <Field label="Respaldo y criterio de valuación"><Textarea name="notas" maxLength={2000} required/></Field>
   <p>La amortización lineal se calcula al cierre de cada mes, con ajuste de centavos en la última cuota. El alta corresponde a una apertura patrimonial. Las compras y sus pagos se respaldan con sus comprobantes.</p>
  </FormDialog>}
  {assets.map(asset=><div key={asset.id} className="border-b py-3"><p className="font-medium">{asset.nombre}</p><p>{fmtARS(Number(asset.valor_origen))} · residual {fmtARS(Number(asset.valor_residual))} · {asset.vida_util_meses} meses desde {asset.primer_mes}</p><p>{asset.notas}</p></div>)}
 </Section>;
}
