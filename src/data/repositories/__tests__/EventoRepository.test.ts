import {Database} from '@nozbe/watermelondb';
import LokiJSAdapter from '@nozbe/watermelondb/adapters/lokijs';
import {schema} from '../../schema/schema';
import AnimalModel from '../../models/AnimalModel';
import EventoModel from '../../models/EventoModel';
import LoteModel from '../../models/LoteModel';
import {registerAnimals} from '../registration';
import {EventoRepository} from '../EventoRepository';
import {eventCaptureSchema} from '../eventCapture';

let database: Database, repo: EventoRepository, animal: AnimalModel;
const timestamp = 1800000000000;
beforeEach(async () => {
  database = new Database({adapter: new LokiJSAdapter({schema, useWebWorker: false,
    useIncrementalIndexedDB: false, extraLokiOptions: {autosave: false}}),
  modelClasses: [AnimalModel, EventoModel, LoteModel]});
  repo = new EventoRepository(database);
  [animal] = await registerAnimals(database, ['000123456789012'], {sexo: 'H', categoria: 'Vaca', estado: 'ACTIVO', loteId: null});
});
function tacto() {
  return {animalId: animal.id, tipo: 'TACTO' as const, tactoResultado: 'vacia' as const,
    captureId: 'tacto-capture-one', timestamp, notas: 'Revisada en manga'};
}
it('preserves category, stock, weight and the original animal while capturing/replaying an empty diagnosis', async () => {
  const original = {...animal._raw};
  const first = await repo.create(tacto());
  const repeated = await repo.create(tacto());
  expect(repeated.id).toBe(first.id);
  expect(first.timestamp).toBe(timestamp);
  expect(first.notas).toBe('tacto:vacia Revisada en manga');
  expect(animal._raw).toEqual(original);
  expect(await database.get('animals').query().fetchCount()).toBe(1);
  expect(await database.get('eventos').query().fetchCount()).toBe(2); // opening + diagnosis
});
it('rejects changed payloads using the same capture identity', async () => {
  await repo.create(tacto());
  await expect(repo.create({...tacto(), tactoResultado: 'prenada'})).rejects.toThrow('otros datos');
  expect(await database.get('eventos').query().fetchCount()).toBe(2);
});
it.each([
  {sexo: 'M', categoria: 'Toro', estado: 'ACTIVO'},
  {sexo: 'H', categoria: 'Ternera', estado: 'ACTIVO'},
  {sexo: 'H', categoria: 'Vaca', estado: 'MUERTO'},
])('rejects an ineligible animal at the repository boundary: %j', async values => {
  await database.write(() => animal.update(row => Object.assign(row, values)));
  await expect(repo.create(tacto())).rejects.toThrow(/tacto|revisión/);
  expect(await database.get('eventos').query().fetchCount()).toBe(1);
});
it('requires an explicit result and refuses malformed weights before a write', () => {
  expect(eventCaptureSchema.safeParse({animalId: animal.id, tipo: 'TACTO'}).success).toBe(false);
  for (const valor of [0, -1, NaN, Infinity, 10000]) {
    expect(eventCaptureSchema.safeParse({animalId: animal.id, tipo: 'PESAJE', valor}).success).toBe(false);
  }
});
it('retries a failed atomic capture without a partial event or category change', async () => {
  const original = {...animal._raw};
  jest.spyOn(database, 'batch').mockRejectedValueOnce(new Error('disk full'));
  await expect(repo.create(tacto())).rejects.toThrow('disk full');
  expect(animal._raw).toEqual(original);
  expect(await database.get('eventos').query().fetchCount()).toBe(1);
  const saved = await repo.create(tacto());
  expect(saved.id).toBe('tacto-capture-one');
  expect(await database.get('eventos').query().fetchCount()).toBe(2);
});
it('updates animal weight and weighing event atomically, replaying without overwriting a subsequent weight', async () => {
  const capture = {animalId: animal.id, tipo: 'PESAJE' as const, valor: 250.5, timestamp, captureId: 'weighing-one'};
  await repo.create(capture);
  await repo.create({...capture, valor: 260, timestamp: timestamp + 1, captureId: 'weighing-two'});
  await repo.create(capture);
  expect(animal.pesoActual).toBe(260);
  expect(await database.get('eventos').query().fetchCount()).toBe(3);
});
