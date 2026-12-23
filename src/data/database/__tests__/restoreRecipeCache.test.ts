import {Database} from '@nozbe/watermelondb';
import LokiJSAdapter from '@nozbe/watermelondb/adapters/lokijs';
import AsyncStorage from '@react-native-async-storage/async-storage';
import {schema} from '../../schema/schema';
import RacionModel from '../../models/RacionModel';
const mockArchive = jest.fn<Promise<unknown[] | null>, []>();
jest.mock('../recipeArchiveReader', () => ({readRecipeArchive: () => mockArchive()}));
import {restoreRecipeCache, RECIPE_RECOVERY_KEY, RECIPE_FULL_PULL_KEY} from '../restoreRecipeCache';
let database: Database;
const recipe = {id: 'recipe', _status: 'synced', _changed: '', nombre: 'Mezcla anterior', descripcion: 'Respaldo', activa: 1, created_at: 10, updated_at: 20};
const plan = {id: 'legacy-plan', _status: 'created', _changed: 'kg_dia_animal', lote_id: 'lot', suplemento_id: 'food',
  kg_dia_animal: 1.5, fecha_inicio: 10, fecha_fin: null, notas: 'Captura anterior', activa: 1, created_at: 10, updated_at: 20};
beforeEach(() => {
  mockArchive.mockReset(); jest.restoreAllMocks();
  const storage = new Map<string, string>();
  jest.mocked(AsyncStorage.getItem).mockImplementation(async key => storage.get(key) ?? null);
  jest.mocked(AsyncStorage.setItem).mockImplementation(async (key, value) => {storage.set(key, value);});
  database = new Database({adapter: new LokiJSAdapter({schema, useWebWorker: false, useIncrementalIndexedDB: false, extraLokiOptions: {autosave: false}}), modelClasses: [RacionModel]});
});
it('preserves every legacy column/status and rebuilds only confirmed canonical recipes once', async () => {
  mockArchive.mockResolvedValue([recipe, plan]);
  await restoreRecipeCache(database);
  const restored = await database.get<RacionModel>('raciones').find('recipe');
  expect(restored.nombre).toBe('Mezcla anterior'); expect(restored.createdAt.getTime()).toBe(10);
  expect(restored.syncStatus).toBe('synced');
  expect(JSON.parse((await AsyncStorage.getItem(RECIPE_RECOVERY_KEY))!)).toEqual([recipe, plan]);
  expect(await database.get('raciones').query().fetchCount()).toBe(1);
  expect(await database.adapter.getLocal(RECIPE_FULL_PULL_KEY)).toBe('pending');
  await restoreRecipeCache(database); expect(mockArchive).toHaveBeenCalledTimes(1);
});
it('does not change the cache or mark recovery complete when its backup fails', async () => {
  mockArchive.mockResolvedValue([recipe, plan]);
  jest.spyOn(AsyncStorage, 'setItem').mockRejectedValueOnce(new Error('storage full'));
  await expect(restoreRecipeCache(database)).rejects.toThrow('storage full');
  expect(await database.get('raciones').query().fetchCount()).toBe(0);
  expect(await database.adapter.getLocal(RECIPE_FULL_PULL_KEY)).toBeNull();
  await restoreRecipeCache(database);
  expect(await database.get('raciones').query().fetchCount()).toBe(1);
});
it('preserves malformed or pending rows for review instead of inventing missing recipe data', async () => {
  const incomplete = {...recipe, id: 'unconfirmed', _status: 'created'};
  mockArchive.mockResolvedValue([plan, incomplete, {id: 'unknown', fecha_inicio: null}]);
  await restoreRecipeCache(database);
  expect(await database.get('raciones').query().fetchCount()).toBe(0);
  expect(JSON.parse((await AsyncStorage.getItem(RECIPE_RECOVERY_KEY))!)).toHaveLength(3);
});
