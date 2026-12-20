import {z} from 'zod';
import {amountSchema,daySchema,textSchema} from '@/lib/commands/finance-input';
const zeroMoney=z.string().regex(/^\d{1,12}(\.\d{1,2})?$/);
export const assetPolicySchema=z.object({
 valor_origen:amountSchema,valor_residual:zeroMoney,
 vida_util_meses:z.coerce.number().int().min(1).max(1200),
 primer_mes:z.string().regex(/^\d{4}-(0[1-9]|1[0-2])$/),
});
export const assetPurchaseSchema=assetPolicySchema.extend({
 nombre:textSchema.max(200),fecha:daySchema,vencimiento:daySchema,tercero_id:textSchema,
 comprobante:textSchema.max(200),notas:textSchema.max(2000),pagado:amountSchema.optional(),cuenta_id:textSchema.optional(),
}).refine(value=>Number(value.valor_residual)<=Number(value.valor_origen),{path:['valor_residual'],message:'El residual no puede superar el valor de origen.'});
export const assetRevalueSchema=assetPolicySchema.extend({
 id:textSchema,expected_version:z.coerce.number().int().positive(),notas:textSchema.max(2000),
}).refine(value=>Number(value.valor_residual)<=Number(value.valor_origen),{path:['valor_residual'],message:'El residual no puede superar el valor declarado.'});
export const assetDisposalSchema=z.object({
 id:textSchema,expected_version:z.coerce.number().int().positive(),fecha:daySchema,
 tipo:z.enum(['VENTA','BAJA']),monto:zeroMoney,tercero_id:z.string().optional(),
 vencimiento:daySchema,comprobante:textSchema.max(200),notas:textSchema.max(2000),
}).refine(value=>value.tipo==='BAJA'?Number(value.monto)===0:Number(value.monto)>0,
 {path:['monto'],message:'Una baja sin venta tiene importe cero; una venta requiere un importe positivo.'});
export interface AssetEvent{
 id:string;activo_id:string;tipo:'REVALUACION'|'VENTA'|'BAJA';fecha:number;notas:string;
 valor_origen:string|null;valor_residual:string|null;vida_util_meses:number|null;primer_mes:string|null;
 valor_libro:string;importe:string;resultado:string;movimiento_id:string|null;anulado_en:number|null;
}
