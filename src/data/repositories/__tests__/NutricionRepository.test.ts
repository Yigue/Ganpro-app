import {Database} from '@nozbe/watermelondb';
import LokiJSAdapter from '@nozbe/watermelondb/adapters/lokijs';
import {schema} from '../../schema/schema';
import LoteModel from '../../models/LoteModel';
import SuplementoModel from '../../models/SuplementoModel';
import RacionModel from '../../models/RacionModel';
import CondicionCorporalModel from '../../models/CondicionCorporalModel';
import {NutricionRepository} from '../NutricionRepository';
let database: Database, repo: NutricionRepository, loteId: string;
beforeEach(async () => {
  database = new Database({adapter: new LokiJSAdapter({schema, useWebWorker: false, useIncrementalIndexedDB: false, extraLokiOptions: {autosave: false}}),
    modelClasses: [LoteModel, SuplementoModel, RacionModel, CondicionCorporalModel]});
  repo = new NutricionRepository(database);
  loteId = (await database.write(() => database.get<LoteModel>('lotes').create(lote => {lote.nombre = 'Ensayo';}))).id;

});
it('reads the canonical formula fields used by the server without obsolete per-lot columns', async () => {
  const recipe = await database.write(() => database.get<RacionModel>('raciones').create(row => {
    row.nombre = 'Mezcla'; row.descripcion = 'Fórmula configurada'; row.activa = true;
  }));
  expect(recipe.nombre).toBe('Mezcla'); expect(recipe.descripcion).toBe('Fórmula configurada');
});
it('rejects invalid body condition and dry-matter percentages before writing', async () => {
  await expect(repo.createCC({loteId, fecha: Date.now(), score: 10})).rejects.toThrow('entre 1 y 9');
  await expect(repo.createSuplemento({nombre: 'Inválido', tipo: 'FORRAJE', materiaSecaPct: 101})).rejects.toThrow('porcentajes');
  expect(await database.get('condicion_corporal').query().fetchCount()).toBe(0);
});
