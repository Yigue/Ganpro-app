'use client';
import {Field,Input,Textarea} from '@/components/ui/input';
import {businessToday} from '@/lib/calc/business-date';
export function CorrectionFields(){return <>
 <Field label="Fecha de la corrección"><Input name="fecha" type="date" defaultValue={businessToday()} max={businessToday()} required/></Field>
 <Field label="Motivo y respaldo de la corrección"><Textarea name="motivo" maxLength={2000} required/></Field>
 <details><summary className="cursor-pointer text-sm underline">Conciliación física y de valor (opcional)</summary><div className="mt-3 grid gap-3">
  <Field label="Kilos físicos respaldados de la reversión"><Input name="kg_confirmados" type="number" min="0.0001" step="0.0001"/></Field>
  <Field label="Valor respaldado de esas existencias (ARS)"><Input name="valor_confirmado" type="number" min="0" step="0.01"/></Field>
  <p>Usá valores documentados. Si faltan, quedan desconocidos y el siguiente corte informa producción o resultado pendientes; no presenta la corrección como crecimiento o ganancia.</p>
 </div></details>
 </>;}
