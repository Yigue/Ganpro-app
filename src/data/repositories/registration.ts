import {NativeValidationError} from '@shared/utils/nativeValidation';
import type {Database} from '@nozbe/watermelondb';
import {Q} from '@nozbe/watermelondb';
import type AnimalModel from '../models/AnimalModel';
import type EventoModel from '../models/EventoModel';
import type LoteModel from '../models/LoteModel';
import {normalizeRfid,isValidRfid} from '@shared/utils/rfidUtils';
export interface RegistrationDefaults{sexo:string;categoria:string;raza?:string;estado:string;loteId:string|null}
export class RegistrationValidationError extends NativeValidationError {}
const femaleCategories=new Set(['Ternera','Vaca','Vaquillona']);
const maleCategories=new Set(['Ternero','Novillo','Toro','Novillito','Torito']);
/** An interrupted session can register the same RFID again without creating another animal. */
export async function registerAnimals(database:Database,readings:string[],defaults:RegistrationDefaults):Promise<AnimalModel[]>{
 const rfids=readings.map(normalizeRfid);
 if(!rfids.length||rfids.some(rfid=>!isValidRfid(rfid))||new Set(rfids).size!==rfids.length
  ||(!maleCategories.has(defaults.categoria)&&!femaleCategories.has(defaults.categoria))
  ||!['M','H'].includes(defaults.sexo)||defaults.estado!=='ACTIVO'
  ||(defaults.sexo==='M')!==maleCategories.has(defaults.categoria)){
  throw new RegistrationValidationError('Revisá las lecturas y la categoría del alta.');
 }
 return database.write(async()=>{
  if(defaults.loteId)await database.get<LoteModel>('lotes').find(defaults.loteId);
  const existing=await database.get<AnimalModel>('animals').query(Q.where('rfid',Q.oneOf(rfids))).fetch();
  const byRfid=new Map<string,AnimalModel>();
  for(const animal of existing){
   if(byRfid.has(animal.rfid!)||animal.estado!=='ACTIVO'||animal.sexo!==defaults.sexo||animal.categoria!==defaults.categoria){
    throw new RegistrationValidationError('Una lectura identifica un animal que requiere revisión.');
   }
   byRfid.set(animal.rfid!,animal);
  }
  const timestamp=Date.now();
  const created=rfids.filter(rfid=>!byRfid.has(rfid)).map(rfid=>database.get<AnimalModel>('animals').prepareCreate(animal=>{
   animal.idCaravana='SIN-CARAVANA-'+animal.id;
   animal.rfid=rfid;animal.sexo=defaults.sexo;animal.categoria=defaults.categoria;
   animal.raza=defaults.raza??'';animal.estado='ACTIVO';animal.loteId=defaults.loteId === '' ? null : defaults.loteId;
  }));
  const events=created.map(animal=>database.get<EventoModel>('eventos').prepareCreate(event=>{
   event.animalId=animal.id;event.tipo='ALTA_INICIAL';event.valor=null;
   event.timestamp=timestamp;event.notas='Alta inicial por lectura electrónica.';event.loteDestinoId=null;
  }));
  if(created.length)await database.batch(...created,...events);
  created.forEach(animal=>byRfid.set(animal.rfid!,animal));
  return rfids.map(rfid=>byRfid.get(rfid)!);
 });
}
