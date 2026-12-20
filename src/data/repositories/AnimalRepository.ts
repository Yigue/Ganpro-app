import {registerAnimals} from './registration';
import {applyManga} from './MangaRepository';
import {resolveAnimalIdentity} from '@shared/utils/animalIdentity';
import type { Database} from '@nozbe/watermelondb';
import { Q } from '@nozbe/watermelondb';
import type AnimalModel from '../models/AnimalModel';
import type EventoModel from '../models/EventoModel';

/**
 * Repository encapsulates all DB access for animals.
 * Components never access the DB directly — they go through repositories.
 */
export class AnimalRepository {
  constructor(private database: Database) {}

  async findByRfid(rfid: string): Promise<AnimalModel | null> {
    rfid=rfid.trim().toUpperCase();
    return resolveAnimalIdentity(
      ()=>this.database.get<AnimalModel>('animals').query(Q.where('rfid',rfid)).fetch(),
      ()=>this.database.get<AnimalModel>('animals').query(Q.where('id_caravana',rfid)).fetch(),
    );
  }

  async findById(id: string): Promise<AnimalModel> {
    return this.database.get<AnimalModel>('animals').find(id);
  }

  async create(params: {
    rfid: string;
    sexo: string;
    categoria: string;
    raza?: string;
    estado: string;
    loteId: string | null;
  }): Promise<AnimalModel> {
    const animals=await registerAnimals(this.database,[params.rfid],params);
    return animals[0];
  }

  /**
   * Atomically moves an animal to a new lote and records the CAMBIO_LOTE evento
   * inside a single database.write() — guarantees inventory stays consistent
   * even if the operation is interrupted.
   */
  async transferToLote(
    animal: AnimalModel,
    toLoteId: string,
    notas = ''
  ): Promise<void> {
    await applyManga(this.database, {action:'CAMBIO_LOTE', ids:[animal.id], weights:{}, lotId:toLoteId, category:null, notes:notas});
  }

  queryActive() {
    return this.database
      .get<AnimalModel>('animals')
      .query(Q.where('estado', 'ACTIVO'));
  }

  queryByLote(loteId: string) {
    return this.database
      .get<AnimalModel>('animals')
      .query(Q.where('lote_id', loteId), Q.where('estado', 'ACTIVO'));
  }

  queryByCategoria(categoria: string) {
    return this.database
      .get<AnimalModel>('animals')
      .query(Q.where('categoria', categoria), Q.where('estado', 'ACTIVO'));
  }

  async updateCategoria(animal: AnimalModel, newCategoria: string): Promise<void> {
    await applyManga(this.database, {action:'CAMBIO_CATEGORIA', ids:[animal.id], weights:{}, lotId:null, category:newCategoria, notes:''});
  }

  async updateEstado(
    animal: AnimalModel,
    newEstado: string,
    notas?: string
  ): Promise<void> {
    await this.database.write(async () => {
      await this.database.get<EventoModel>('eventos').create((evento) => {
        evento.animalId = animal.id;
        evento.tipo = 'BAJA';
        evento.notas = notas ?? '';
        evento.timestamp = Date.now();
      });
      await animal.update((a) => {
        a.estado = newEstado;
      });
    });
  }
}
