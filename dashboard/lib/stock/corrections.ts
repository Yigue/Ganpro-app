import {z} from 'zod';
import {daySchema,textSchema} from '@/lib/commands/finance-input';
const kg=z.coerce.number().finite().positive().max(1000000).optional();
const value=z.string().regex(/^\d{1,12}(\.\d{1,2})?$/).optional();
export const physicalCorrection=z.object({
 id:textSchema,expected_version:z.coerce.number().int().positive(),fecha:daySchema,
 motivo:textSchema.max(2000),kg_confirmados:kg,valor_confirmado:value,
});
export const movementCorrection=physicalCorrection.extend({origen:z.enum(['EVENTO','TRASLADO']),animal_version:z.coerce.number().int().positive()});
export interface PhysicalCorrection{
 id:string;referencia:string;tipo:string;animales:string[];fecha:number;fecha_original:number;
 kg_ajuste:string|null;valor_ajuste:string|null;motivo:string;registrado_en:number;
}
export const birthCorrection=physicalCorrection.extend({crias_version:z.record(z.string(),z.coerce.number().int().positive())});
