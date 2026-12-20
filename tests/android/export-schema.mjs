import {mkdirSync, writeFileSync} from 'node:fs';
import {dirname} from 'node:path';
import {schema} from '../../src/data/schema/schema.ts';
import {recipeArchiveSql} from '../../src/data/schema/recipeArchiveSql.ts';
import {encodeSchema} from '@nozbe/watermelondb/adapters/sqlite/encodeSchema/index.js';
const destination = process.argv[2] ?? 'pilot-artifact/sqlite-schema.json';
mkdirSync(dirname(destination), {recursive: true});
writeFileSync(destination, JSON.stringify({version: schema.version, tables: schema.tables, sql: encodeSchema(schema), migration: recipeArchiveSql}));
console.log(`Exported native SQLite fixture schema v${schema.version}`);
