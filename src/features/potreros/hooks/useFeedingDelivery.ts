import {useCommandCapture} from '@shared/hooks/useCommandCapture';
import {useEffect, useState} from 'react';
import {Alert} from 'react-native';
import {Q} from '@nozbe/watermelondb';
import {z} from 'zod';
import {useDatabase} from '@shared/hooks/useDatabase';
import {parseDecimal} from '@shared/utils/numericInput';
import {nativeUserMessage, NativeValidationError} from '@shared/utils/nativeUserMessage';
import {useCommandQueue} from '@store/commandQueueStore';
import type AnimalModel from '@data/models/AnimalModel';
import type LoteModel from '@data/models/LoteModel';
import type PotreroModel from '@data/models/PotreroModel';
import type RacionModel from '@data/models/RacionModel';
interface Option {id: string; nombre: string}
interface Recipe extends Option {version: number}
interface Target {id: string; loteId: string; potreroId: string; nombre: string}
interface Options {recipes: Recipe[]; targets: Target[]}
export const deliverySchema = z.object({lote_id: z.string().min(1), potrero_id: z.string().min(1),
  formula_version: z.number().int().nonnegative(), racion_id: z.string().min(1), cantidad_kg: z.number().finite().positive(), fecha: z.number().int().positive(), notas: z.string()});
/** A delivery is total as-fed kg, not a per-animal daily plan. Stock/cost/MS confirm together on the server. */
export function useFeedingDelivery(visible: boolean, onClose: () => void) {
  const database = useDatabase();
  const capture = useCommandCapture(visible);
  const [options, setOptions] = useState<Options>({recipes: [], targets: []});
  const [targetId, setTarget] = useState<string | null>(null);
  const [recipeId, setRecipe] = useState<string | null>(null);
  const [kg, setKg] = useState(''), [notes, setNotes] = useState('');
  const [error, setError] = useState<string | null>(null), [saving, setSaving] = useState(false);
  useEffect(() => {
    let current = true;
    if (visible) {
      setTarget(null); setRecipe(null); setKg(''); setNotes(''); setError(null); setOptions({recipes: [], targets: []});
      void Promise.all([
        database.get<RacionModel>('raciones').query(Q.where('activa', true)).fetch(),
        database.get<AnimalModel>('animals').query(Q.where('estado', 'ACTIVO')).fetch(),
        database.get<LoteModel>('lotes').query().fetch(), database.get<PotreroModel>('potreros').query().fetch(),
      ]).then(([recipes, animals, lots, paddocks]) => {
        const targets = new Map<string, Target>();
        for (const animal of animals) {
          const lot = lots.find(row => row.id === animal.loteId), paddock = paddocks.find(row => row.id === animal.potreroId);
          if (lot && paddock) {
            const id = JSON.stringify([lot.id, paddock.id]);
            targets.set(id, {id, loteId: lot.id, potreroId: paddock.id, nombre: `${lot.nombre} · ${paddock.nombre}`});
          }
        }
        if (current) setOptions({recipes: recipes.map(row => ({id: row.id, nombre: row.nombre, version: row.formulaVersion ?? 0})), targets: [...targets.values()]});
      }).catch((failure: unknown) => {
        if (current) setError(nativeUserMessage(failure, 'feeding.options', 'No se pudieron consultar las fórmulas y destinos.'));
      });
    }
    return () => {current = false;};
  }, [visible, database]);
  async function save() {
    if (saving) return;
    try {
      const target = options.targets.find(row => row.id === targetId);
      const recipe = options.recipes.find(row => row.id === recipeId);
      const amount = parseDecimal(kg);
      if (!target || !recipe || amount == null || amount <= 0) throw new NativeValidationError('Elegí destino, fórmula y kg totales positivos. Podés usar coma decimal.');
      if (notes.trim().length > 2000) throw new NativeValidationError('Las notas admiten hasta 2.000 caracteres.');
      await capture(async ({key: captureKey, fecha}) => {
        setSaving(true);
        try {
      const data = deliverySchema.parse({lote_id: target.loteId, potrero_id: target.potreroId, racion_id: recipe.id, formula_version: recipe.version,
        cantidad_kg: amount, fecha, notas: notes.trim()});
      const key = await useCommandQueue.getState().enqueue('nutrition.deliver', data, captureKey);
      Alert.alert('Entrega capturada', `Pendiente de confirmación del servidor. El descuento de insumos, materia seca y costo se confirman juntos. Referencia: ${key}`);
      onClose();
        } catch (failure) {
          setError(nativeUserMessage(failure, 'feeding.capture', 'No se pudo conservar la entrega.'));
        } finally {setSaving(false);}
      });
    } catch (failure) {
      setError(nativeUserMessage(failure, 'feeding.capture', 'No se pudo conservar la entrega.'));
    }
  }
  return {...options, targetId, setTarget, recipeId, setRecipe, kg, setKg, notes, setNotes, error, saving, save};
}
