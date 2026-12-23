import {NativeValidationError} from '@shared/utils/nativeValidation';
import type { Database} from '@nozbe/watermelondb';
import { Q } from '@nozbe/watermelondb';
import type AnimalModel from '../models/AnimalModel';
import type EventoModel from '../models/EventoModel';
import {canCaptureTacto, parseEventCapture} from './eventCapture';

export class EventoRepository {
  constructor(private database: Database) {}

  /** One local capture, replayable by identity; no reproductive-cycle state is inferred. */
  async create(input: unknown): Promise<EventoModel> {
    const params = parseEventCapture(input);
    return this.database.write(async () => {
      if (params.captureId) {
        const [existing] = await this.database.get<EventoModel>('eventos').query(Q.where('id', params.captureId)).fetch();
        if (existing) {
          if (existing.animalId !== params.animalId || existing.tipo !== params.tipo || existing.valor !== params.valor ||
            existing.notas !== params.notas || (params.timestamp != null && existing.timestamp !== params.timestamp)) {
            throw new NativeValidationError('La captura ya tiene otros datos. Revisá el historial antes de registrar otra.');
          }
          return existing;
        }
      }
      const animal = await this.database.get<AnimalModel>('animals').find(params.animalId);
      if (animal.estado !== 'ACTIVO') throw new NativeValidationError('El animal requiere revisión.');
      if (params.tipo === 'TACTO' && !canCaptureTacto(animal)) {
        throw new NativeValidationError('El tacto requiere una vaca o vaquillona activa, registrada como hembra.');
      }
      const update = params.tipo === 'PESAJE' ? animal.prepareUpdate(record => {record.pesoActual = params.valor!;}) : null;
      const event = this.database.get<EventoModel>('eventos').prepareCreate(record => {
        if (params.captureId) record._raw.id = params.captureId;
        record.animalId = params.animalId;
        record.tipo = params.tipo;
        record.valor = params.valor ?? null;
        record.notas = params.notas ?? '';
        record.loteDestinoId = null;
        record.timestamp = params.timestamp ?? Date.now();
      });
      await this.database.batch(...(update ? [update, event] : [event]));
      return event;
    });
  }

  async keepIncompleteAsObservation(id: string): Promise<void> {
    await this.database.write(async () => {
      const record=await this.database.get<EventoModel>('eventos').find(id);
      if(record.syncStatus!=='created'||record.tipo!=='PESAJE'||(record.valor!=null&&record.valor>0&&Number.isFinite(record.valor))) {
        throw new NativeValidationError('La captura requiere otra revisión.');
      }
      await record.update(event=>{
        event.tipo='PESAJE_INCOMPLETO';
        event.notas='Captura original PESAJE sin peso válido; conservada como observación. '+event.notas;
      });
    });
  }

  queryByAnimal(animalId: string) {
    return this.database
      .get<EventoModel>('eventos')
      .query(Q.where('animal_id', animalId), Q.sortBy('timestamp', Q.desc));
  }

  queryRecent(limit = 50) {
    return this.database
      .get<EventoModel>('eventos')
      .query(Q.sortBy('timestamp', Q.desc), Q.take(limit));
  }
}
