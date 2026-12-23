import {z} from 'zod';
export interface FinancialDraft {
  tipo: 'GASTO' | 'INGRESO'; categoria: string; monto: string;
  descripcion: string; counterparty: string; dteNumero: string;
}
export const emptyFinancialDraft: FinancialDraft = {tipo: 'GASTO', categoria: 'OTRO', monto: '', descripcion: '', counterparty: '', dteNumero: ''};
/** Keep declared cents as text; reject excess precision instead of rounding a business amount. */
export function documentAmount(input: string): string | null {
  const value = input.trim().replace(',', '.');
  if (!/^\d{1,12}(?:\.\d{1,2})?$/.test(value)) return null;
  const [integer, fraction = ''] = value.split('.');
  const result = `${integer.replace(/^0+(?=\d)/, '')}.${fraction.padEnd(2, '0')}`;
  return result === '0.00' ? null : result;
}
export const financialDocumentSchema = z.object({
  tipo: z.enum(['GASTO', 'INGRESO']), categoria: z.enum(['SANIDAD', 'NUTRICION', 'ALQUILER', 'OTRO']),
  monto: z.string().regex(/^\d{1,12}\.\d{2}$/).refine(value => value !== '0.00'),
  fecha: z.number().int().positive(), vencimiento: z.number().int().positive(),
  contraparte: z.string().trim().min(1).max(200), descripcion: z.string().trim().max(2000), dte_numero: z.string().trim().max(120),
});
