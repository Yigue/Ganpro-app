import {recordNativeFailure} from '@shared/utils/nativeFailure';
import { Database } from '@nozbe/watermelondb';
import SQLiteAdapter from '@nozbe/watermelondb/adapters/sqlite';
import { schema } from '../schema/schema';
import { migrations } from '../schema/migrations';
import {
  AnimalModel,
  LoteModel,
  EventoModel,
  SyncLogModel,
  ProtocoloIATFModel,
  EtapaProtocoloModel,
  CondicionCorporalModel,
  SuplementoModel,
  RacionModel,
  MovimientoFinancieroModel,
  PrecioMercadoModel,
  AgregadoFinancieroModel,
} from '../models';
import { OperationCatalogModel } from '../models/OperationCatalogModel';
import { OperationLogModel } from '../models/OperationLogModel';
import { ScheduledOperationModel } from '../models/ScheduledOperationModel';
import { AnimalMovementModel } from '../models/AnimalMovementModel';
import { MangaActionQueueModel } from '../models/MangaActionQueueModel';
import PotreroModel from '../models/PotreroModel';
import { PotreroFeedingLogModel } from '../models/PotreroFeedingLogModel';

const adapter = new SQLiteAdapter({
  schema,
  migrations,
  // Match the Expo plugin's async bridge; the legacy JSI host hook was removed in RN 0.81.
  jsi: false,
  onSetUpError: (error) => {
    recordNativeFailure(error, 'database.adapter-setup');
  },
});

export const database = new Database({
  adapter,
  modelClasses: [
    AnimalModel,
    LoteModel,
    EventoModel,
    SyncLogModel,
    ProtocoloIATFModel,
    EtapaProtocoloModel,
    CondicionCorporalModel,
    SuplementoModel,
    RacionModel,
    MovimientoFinancieroModel,
    PrecioMercadoModel,
    AgregadoFinancieroModel,
    // V3 models
    OperationCatalogModel,
    OperationLogModel,
    ScheduledOperationModel,
    AnimalMovementModel,
    MangaActionQueueModel,
    PotreroModel,
    PotreroFeedingLogModel,
  ],
});

