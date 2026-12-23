import type {Database} from '@nozbe/watermelondb';
import {readRecipeArchive} from './recipeArchiveReader';
import AsyncStorage from '@react-native-async-storage/async-storage';
import {z} from 'zod';
import type RacionModel from '../models/RacionModel';
const archivedRow = z.object({id: z.string(), _status: z.string(), nombre: z.string().optional(),
  formula_version: z.number().int().nonnegative().nullish(), descripcion: z.string().nullish(), activa: z.union([z.boolean(), z.number()]),
  created_at: z.number(), updated_at: z.number()}).passthrough();
export const RECIPE_RECOVERY_KEY = 'ganpro-recovery-raciones-v3';
const restoredKey = 'ganpro-recipes-v4-restored';
export const RECIPE_FULL_PULL_KEY = 'ganpro-recipes-v4-pull';

/** Keep every old column/status for review; only confirmed recipe-shaped rows rebuild the cache. */
export async function restoreRecipeCache(database: Database): Promise<void> {
  if (await database.adapter.getLocal(restoredKey) === 'done') return;
  const collection = database.get<RacionModel>('raciones');
  const raw = await readRecipeArchive(database);
  if (raw !== null) {
    // The SQL archive is retained too. A failed backup stops startup rather than discarding pending legacy plans.
    await AsyncStorage.setItem(RECIPE_RECOVERY_KEY, JSON.stringify(raw));
    const rows = raw.flatMap(row => {const parsed = archivedRow.safeParse(row); return parsed.success ? [parsed.data] : [];});
    await database.write(async () => {
      const existing = new Set((await collection.query().fetch()).map(row => row.id));
      const recipes = rows.filter(row => row._status === 'synced' && row.nombre !== undefined && !existing.has(row.id));
      await database.batch(...recipes.map(row => collection.prepareCreate(recipe => {
        recipe._raw.id = row.id;
        recipe.nombre = row.nombre!;
        recipe.formulaVersion = row.formula_version ?? 0;
        recipe.descripcion = row.descripcion ?? '';
        recipe.activa = Boolean(row.activa);
        Object.assign(recipe._raw, {created_at: row.created_at, updated_at: row.updated_at});
        recipe._raw._status = 'synced';
        recipe._raw._changed = '';
      })));
    });
    await database.adapter.setLocal(RECIPE_FULL_PULL_KEY, 'pending');
  }
  await database.adapter.setLocal(restoredKey, 'done');
}
