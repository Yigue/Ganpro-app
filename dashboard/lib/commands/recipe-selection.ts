import {z} from 'zod';
/** The option carries its exact recipe revision; an obsolete draft cannot silently select a reformulation. */
export const recipeSelection = z.string().transform((raw, context): unknown => {
  try {return JSON.parse(raw) as unknown;}
  catch {
    context.addIssue({code: 'custom', message: 'Volvé a seleccionar la fórmula actual.'});
    return z.NEVER;
  }
}).pipe(z.object({id: z.string().min(1), version: z.number().int().nonnegative()}));
