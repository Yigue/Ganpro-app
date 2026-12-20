import {NativeValidationError} from '@shared/utils/nativeValidation';
import type { Database} from '@nozbe/watermelondb';
import { Q } from '@nozbe/watermelondb';
import type AnimalModel from '../models/AnimalModel';
import type EventoModel from '../models/EventoModel';

export class EventoRepository {
  constructor(private database: Database) {}

  async create(params: {
    animalId: string;
    tipo: string;
    valor?: number;
    notas?: string;
    loteDestinoId?: string;
    timestamp?: number;
  }): Promise<EventoModel> {
    if (params.tipo === 'PESAJE' && (params.valor == null || !Number.isFinite(params.valor) || params.valor <= 0 || params.valor > 9999)) {
      throw new NativeValidationError('Ingresá un peso válido entre 0 y 9999 kg.');
    }
    return this.database.write(async () => {
      const animal = await this.database.get<AnimalModel>('animals').find(params.animalId);
      if (animal.estado !== 'ACTIVO') throw new NativeValidationError('El animal requiere revisión.');
      const update = params.tipo === 'PESAJE' ? animal.prepareUpdate(record => {record.pesoActual = params.valor!;}) : null;
      const event = this.database.get<EventoModel>('eventos').prepareCreate(record => {
        record.animalId = params.animalId;
        record.tipo = params.tipo;
        record.valor = params.valor ?? null;
        record.notas = params.notas ?? '';
        record.loteDestinoId = params.loteDestinoId ?? null;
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
