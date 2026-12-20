import {NativeValidationError} from '@shared/utils/nativeValidation';
import type {Database} from '@nozbe/watermelondb';
import {Q} from '@nozbe/watermelondb';
import type AnimalModel from '../models/AnimalModel';
import type EventoModel from '../models/EventoModel';
import type AnimalMovementModel from '../models/AnimalMovementModel';
import type LoteModel from '../models/LoteModel';
import {positiveWeight} from '@shared/utils/numericInput';

export interface MangaChange {
  action: 'PESAJE' | 'CAMBIO_LOTE' | 'CAMBIO_CATEGORIA';
  ids: string[];
  capturedAt?: Record<string, number>;
  captureIds?: Record<string, string>;
  weights: Record<string, string>;
  lotId: string | null;
  category: string | null;
  notes: string;
}
const femaleCategories = new Set(['Ternera','Vaca','Vaquillona']);
const maleCategories = new Set(['Ternero', 'Novillo', 'Toro', 'Novillito', 'Torito']);
/** Validate the entire selection before committing local records in one database batch. */
export async function applyManga(database: Database, change: MangaChange): Promise<void> {
  await database.write(async () => {
    const animals = await Promise.all([...new Set(change.ids)].map(id => database.get<AnimalModel>('animals').find(id)));
    if (!animals.length || animals.some(animal => animal.estado !== 'ACTIVO')) {
      throw new NativeValidationError('Revisá los animales de la selección.');
    }
    if (change.action === 'CAMBIO_LOTE') {
      if (!change.lotId) throw new NativeValidationError('Elegí un lote.');
      await database.get<LoteModel>('lotes').find(change.lotId);
    }
    if (change.action === 'PESAJE' && animals.some(animal => positiveWeight(change.weights[animal.id] ?? '') == null)) {
      throw new NativeValidationError('Completá el peso individual de cada animal.');
    }
    if (change.action === 'CAMBIO_CATEGORIA' && (!change.category || (!maleCategories.has(change.category)&&!femaleCategories.has(change.category)) || animals.some(animal => (animal.sexo === 'M') !== maleCategories.has(change.category!)))) {
      throw new NativeValidationError('La categoría debe corresponder al sexo de todos los animales.');
    }
    const timestamp = Date.now();
    const eventIds = animals.map(animal => change.captureIds?.[animal.id] ? change.captureIds[animal.id] : change.capturedAt?.[animal.id] != null
      ? 'manga-' + animal.id + '-' + change.capturedAt[animal.id] + '-' + change.action
      : null);
    if (eventIds.every(id => id != null)) {
      const found = await database.get<EventoModel>('eventos').query(Q.where('id', Q.oneOf(eventIds))).fetch();
      if (found.length === animals.length) {
        const compatible=found.every(event=>{
          const expectedNotes=change.action==='CAMBIO_CATEGORIA'?'Categoría '+change.category+' · '+change.notes:change.notes;
          return event.notas===expectedNotes && (change.action!=='PESAJE'||event.valor===positiveWeight(change.weights[event.animalId]??''))
           && (change.action!=='CAMBIO_LOTE'||event.loteDestinoId===change.lotId);
        });
        if(!compatible)throw new NativeValidationError('La captura ya tiene otros datos. Revisá el historial antes de crear una nueva lectura.');
        return;
      }
      if (found.length) throw new NativeValidationError('La sesión requiere revisión antes de volver a confirmar.');
    }
    const records = animals.flatMap((animal,index) => {
      const event = database.get<EventoModel>('eventos').prepareCreate(record => {
        if (eventIds[index]) record._raw.id = eventIds[index]!;
        record.animalId = animal.id;
        record.tipo = change.action === 'CAMBIO_CATEGORIA' ? 'RECATEGORIZACION' : change.action;
        record.valor = change.action === 'PESAJE' ? positiveWeight(change.weights[animal.id]) : null;
        record.loteDestinoId = change.action === 'CAMBIO_LOTE' ? change.lotId : null;
        record.notas = change.action==='CAMBIO_CATEGORIA'?'Categoría '+change.category+' · '+change.notes:change.notes;
        record.timestamp = timestamp;
      });
      const movement = change.action === 'CAMBIO_LOTE' ? [database.get<AnimalMovementModel>('animal_movements').prepareCreate(record => {
        record.animalId = animal.id;
        record.loteOrigenId = animal.loteId;
        record.loteDestinoId = change.lotId;
        record.potreroOrigenId = animal.potreroId;
        record.potreroDestinoId = animal.potreroId;
        record.fecha = timestamp;
      })] : [];
      const update = animal.prepareUpdate(record => {
        if (change.action === 'PESAJE') record.pesoActual = positiveWeight(change.weights[animal.id]);
        if (change.action === 'CAMBIO_LOTE') record.loteId = change.lotId!;
        if (change.action === 'CAMBIO_CATEGORIA') record.categoria = change.category!;
      });
      return [event, update, ...movement];
    });
    await database.batch(...records);
  });
}
