import {NativeValidationError} from '@shared/utils/nativeValidation';
import type LoteModel from '../models/LoteModel';
import { Q } from '@nozbe/watermelondb';
import type { Query , Database} from '@nozbe/watermelondb';
import type SuplementoModel from '../models/SuplementoModel';
import type CondicionCorporalModel from '../models/CondicionCorporalModel';

export class NutricionRepository {
  constructor(private database: Database) {}

  // ── Suplementos ─────────────────────────────────────────────────────────────

  async createSuplemento(params: {
    nombre: string;
    tipo: string;
    materiaSecaPct: number;
    proteinaBrutaPct?: number;
    energiaMcalKg?: number;
    precioPorTonelada?: number;
    stockKg?: number;
    proveedor?: string;
  }): Promise<SuplementoModel> {
    if (!params.nombre.trim() || !params.tipo.trim() || !Number.isFinite(params.materiaSecaPct) || params.materiaSecaPct < 0 || params.materiaSecaPct > 100 ||
      [params.proteinaBrutaPct, params.energiaMcalKg, params.precioPorTonelada, params.stockKg].some(value => value != null && (!Number.isFinite(value) || value < 0)) ||
      (params.proteinaBrutaPct != null && params.proteinaBrutaPct > 100)) throw new NativeValidationError('Revisá el nombre, los porcentajes y los importes del suplemento.');
    return this.database.write(async () => {
      return this.database.get<SuplementoModel>('suplementos').create((s) => {
        s.nombre = params.nombre;
        s.tipo = params.tipo;
        s.materiaSecaPct = params.materiaSecaPct;
        s.proteinaBrutaPct = params.proteinaBrutaPct ?? null;
        s.energiaMcalKg = params.energiaMcalKg ?? null;
        s.precioPorTonelada = params.precioPorTonelada ?? null;
        s.stockKg = params.stockKg ?? null;
        s.proveedor = params.proveedor ?? '';
      });
    });
  }

  querySuplementos(): Query<SuplementoModel> {
    return this.database.get<SuplementoModel>('suplementos').query();
  }

  // ── Condición Corporal ──────────────────────────────────────────────────────

  async createCC(params: {
    loteId: string;
    animalId?: string;
    fecha: number;
    score: number;
    evaluador?: string;
    notas?: string;
  }): Promise<CondicionCorporalModel> {
    if (!Number.isFinite(params.score) || params.score < 1 || params.score > 9 || !Number.isFinite(params.fecha)) {
      throw new NativeValidationError('Ingresá condición corporal entre 1 y 9 y una fecha válida.');
    }
    return this.database.write(async () => {
      await this.database.get<LoteModel>('lotes').find(params.loteId);
      return this.database
        .get<CondicionCorporalModel>('condicion_corporal')
        .create((cc) => {
          cc.loteId = params.loteId;
          cc.animalId = params.animalId ?? null;
          cc.fecha = params.fecha;
          cc.score = params.score;
          cc.evaluador = params.evaluador ?? '';
          cc.notas = params.notas ?? '';
        });
    });
  }

  /** Returns all body condition records for a lote, sorted by fecha descending. */
  queryCondicionCorporalByLote(loteId: string): Query<CondicionCorporalModel> {
    return this.database
      .get<CondicionCorporalModel>('condicion_corporal')
      .query(Q.where('lote_id', loteId), Q.sortBy('fecha', Q.desc));
  }
}
