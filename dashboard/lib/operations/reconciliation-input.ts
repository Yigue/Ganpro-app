import {z} from 'zod';
import {daySchema,textSchema} from '@/lib/commands/finance-input';
export const historicalReview=z.object({id:textSchema,expected_version:z.coerce.number().int().positive(),motivo:textSchema.max(1000)});
export const openingReview=historicalReview.extend({fecha:daySchema});
export const recipientsReview=historicalReview.extend({animal_ids:z.array(textSchema).min(1).max(2000)});
