import {z} from 'zod';
import type {FieldState} from '@store/serverStateStore';
import {NativeValidationError} from '@shared/utils/nativeValidation';
export interface TreatmentProps {initialRfid?: string; visible: boolean; onClose: () => void}
export interface TreatmentAnimal {id: string; label: string; categoria: string; sexo: string; estado: string}
export interface TreatmentOperation {id: string; nombre: string; diasCarencia: number}
export type HealthSupply = FieldState['healthSupplies'][number];
export type HealthBatch = FieldState['batches'][number];
export const treatmentInputSchema = z.object({
  animal_id: z.string().min(1), operation_id: z.string().min(1), alcance: z.literal('animal'),
  fecha: z.number().int().positive(), dosis: z.number().positive().nullable(),
  responsable: z.string().trim().max(120, 'El responsable admite hasta 120 caracteres.'),
  insumo_id: z.string().nullable(), partida_id: z.string().nullable(),
  notas: z.string().trim().max(2000, 'Las notas admiten hasta 2.000 caracteres.'),
});
export type TreatmentInput = z.infer<typeof treatmentInputSchema>;
/** A medicine consumes an explicit amount in its stock unit; an empty amount is never one. */
export function validateTreatment(input: TreatmentInput, supply: HealthSupply | undefined, batches: HealthBatch[]) {
  const parsed = treatmentInputSchema.safeParse(input);
  if (!parsed.success) throw new NativeValidationError('Revisá la dosis, el responsable y las notas del tratamiento.');
  if (!supply) return parsed.data;
  if (input.dosis == null) throw new NativeValidationError(`Ingresá la dosis aplicada en ${supply.unit}.`);
  const batch = batches.find(row => row.id === input.partida_id && row.supplyId === supply.id);
  if (!batch) throw new NativeValidationError('Elegí una partida del producto seleccionado.');
  if (batch.expiresAt != null && batch.expiresAt < input.fecha) throw new NativeValidationError('La partida está vencida. Elegí otra.');
  if (batch.quantity < input.dosis) throw new NativeValidationError('La cantidad supera el stock confirmado de la partida.');
  return parsed.data;
}
