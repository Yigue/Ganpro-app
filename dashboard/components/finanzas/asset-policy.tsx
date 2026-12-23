'use client';
import {Field,Input,Textarea} from '@/components/ui/input';
import {businessToday} from '@/lib/calc/business-date';
export function AssetPolicy(){return <>
 <Field label="Valor declarado (ARS)"><Input name="valor_origen" type="number" min="0.01" step="0.01" required/></Field>
 <Field label="Valor residual (ARS)"><Input name="valor_residual" type="number" min="0" step="0.01" defaultValue="0" required/></Field>
 <Field label="Vida útil restante (meses)"><Input name="vida_util_meses" type="number" min="1" max="1200" step="1" required/></Field>
 <Field label="Primer mes de esta política"><Input name="primer_mes" type="month" defaultValue={businessToday().slice(0,7)} required/></Field>
 <Field label="Motivo, fuente y criterio de valuación"><Textarea name="notas" maxLength={2000} required/></Field>
 </>;}
