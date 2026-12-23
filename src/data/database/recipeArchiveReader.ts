import type {Database} from '@nozbe/watermelondb';
import {Q} from '@nozbe/watermelondb';
import type RacionModel from '../models/RacionModel';
/** Read the preserved SQLite table without assuming which of the two v3 layouts it used. */
export async function readRecipeArchive(database: Database): Promise<unknown[] | null> {
  const collection = database.get<RacionModel>('raciones');
  const tables: unknown[] = await collection.query(Q.unsafeSqlQuery("SELECT name FROM sqlite_master WHERE type='table' AND name='raciones_archive_v3'")).unsafeFetchRaw();
  return tables.length ? collection.query(Q.unsafeSqlQuery('SELECT * FROM "raciones_archive_v3"')).unsafeFetchRaw() as Promise<unknown[]> : null;
}
