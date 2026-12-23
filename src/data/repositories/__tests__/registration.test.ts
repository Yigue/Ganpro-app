import {Database} from '@nozbe/watermelondb';
import LokiJSAdapter from '@nozbe/watermelondb/adapters/lokijs';
import {schema} from '../../schema/schema';
import AnimalModel from '../../models/AnimalModel';
import EventoModel from '../../models/EventoModel';
import LoteModel from '../../models/LoteModel';
import {registerAnimals} from '../registration';

let database:Database;
const defaults={sexo:'H',categoria:'Ternera',estado:'ACTIVO',loteId:null};
beforeEach(()=>{
 database=new Database({adapter:new LokiJSAdapter({schema,useWebWorker:false,useIncrementalIndexedDB:false,extraLokiOptions:{autosave:false}}),modelClasses:[AnimalModel,EventoModel,LoteModel]});
});
it('registers two RFID identities and initial events once across a session retry',async()=>{
 const readings=['982111000000011','982111000000012'];
 const first=await registerAnimals(database,readings,defaults);
 expect(first[0].loteId).toBeNull();
 const retry=await registerAnimals(database,readings,defaults);
 expect(retry.map(animal=>animal.id)).toEqual(first.map(animal=>animal.id));
 expect(await database.get('animals').query().fetchCount()).toBe(2);
 expect(await database.get('eventos').query().fetchCount()).toBe(2);
});
it('rejects an invalid category or duplicate reading without writing any animal',async()=>{
 await expect(registerAnimals(database,['982111000000011'],{...defaults,categoria:'Toro'})).rejects.toThrow('categoría');
 await expect(registerAnimals(database,['982111000000011'],{...defaults,categoria:'Desconocida'})).rejects.toThrow('categoría');
 await expect(registerAnimals(database,['982111000000011','982111000000011'],defaults)).rejects.toThrow('lecturas');
 expect(await database.get('animals').query().fetchCount()).toBe(0);
});
it('keeps the entire intake absent when the atomic database batch fails',async()=>{
 jest.spyOn(database,'batch').mockRejectedValueOnce(new Error('disk full'));
 await expect(registerAnimals(database,['982111000000011','982111000000012'],defaults)).rejects.toThrow('disk full');
 expect(await database.get('animals').query().fetchCount()).toBe(0);
 expect(await database.get('eventos').query().fetchCount()).toBe(0);
});
