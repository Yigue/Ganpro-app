import {z} from 'zod';
import {daySchema,textSchema} from '@/lib/commands/finance-input';
export const acquiredPregnancySchema=z.object({madre_id:textSchema,fecha:daySchema,notas:textSchema.max(2000)});
export const offspringSchema=z.object({
 caravana:z.string().trim().max(100).optional(),sexo:z.enum(['M','H']),
 peso:z.coerce.number().finite().positive().max(9999).optional(),
});
export const birthSchema=z.object({id:textSchema,fecha:daySchema,crias:z.array(offspringSchema).min(1).max(3)});
export const parentageSchema=z.object({
 id:textSchema,expected_version:z.coerce.number().int().positive(),madre_id:z.string().optional(),padre_id:z.string().optional(),notas:textSchema.max(2000),
});
