import {z} from 'zod';
import {NativeValidationError} from '@shared/utils/nativeValidation';

const base = z.object({
  animalId: z.string().min(1, 'Elegí un animal.'),
  captureId: z.string().min(1).max(100).optional(),
  timestamp: z.number().int().positive().optional(),
  notas: z.string().trim().max(2000, 'Las notas admiten hasta 2.000 caracteres.').optional(),
});
export const eventCaptureSchema = z.discriminatedUnion('tipo', [
  base.extend({tipo: z.literal('PESAJE'), valor: z.number({error: 'Ingresá un peso válido entre 0 y 9999 kg.'}).positive('Ingresá un peso mayor a cero.').max(9999, 'El peso máximo es 9999 kg.')}),
  base.extend({tipo: z.literal('TACTO'), tactoResultado: z.enum(['prenada', 'vacia'], {error: 'Elegí el resultado del tacto.'})}),
  base.extend({tipo: z.literal('OTRO')}),
]);
export type EventCaptureInput = z.input<typeof eventCaptureSchema>;
export function parseEventCapture(input: unknown) {
  const result = eventCaptureSchema.safeParse(input);
  if (!result.success) throw new NativeValidationError(result.error.issues[0].message);
  const data = result.data;
  return {...data, valor: data.tipo === 'PESAJE' ? data.valor : null,
    notas: data.tipo === 'TACTO'
      ? `tacto:${data.tactoResultado}${data.notas ? ' ' + data.notas : ''}` : data.notas ?? ''};
}
/** Empty pregnancy is a diagnosis, never an automatic decision to cull or recategorize. */
export function canCaptureTacto(animal: {estado: string; sexo: string; categoria: string} | null): boolean {
  return animal?.estado === 'ACTIVO' && animal.sexo === 'H' && ['Vaca', 'Vaquillona', 'Vaca Descarte'].includes(animal.categoria);
}
