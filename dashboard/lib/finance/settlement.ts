import {z} from 'zod';
import {amountSchema,daySchema,textSchema} from '@/lib/commands/finance-input';
export const deductionSchema=z.object({
 tipo:z.enum(['COSTO','RETENCION']),monto:amountSchema,
 concepto:textSchema.max(300),comprobante:textSchema.max(200),
 categoria:z.enum(['COMISION','FLETE','IMPUESTOS','OTRO']).default('OTRO'),
});
export const liquidationSchema=z.object({
 movimiento_id:textSchema,fecha:daySchema,motivo:textSchema.max(2000),
 items:z.array(deductionSchema).min(1).max(30),
});
export const compensationSchema=z.object({
 ingreso_id:textSchema,gasto_id:textSchema,monto:amountSchema,
 fecha:daySchema,motivo:textSchema.max(2000),
});
export interface DocumentCompensation{
 id:string;ingreso_id:string|null;gasto_id:string|null;retencion_id?:string|null;tipo:'COSTO'|'RETENCION'|'APLICACION_RETENCION';
 monto:string;fecha:number;motivo:string;concepto:string;comprobante:string;
 anulado_en:number|null;motivo_anulacion:string|null;
}
