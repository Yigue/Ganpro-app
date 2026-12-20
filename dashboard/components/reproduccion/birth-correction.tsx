'use client';
import {reverseBirth} from '@/app/(dashboard)/stock/correction-actions';
import {FormDialog} from '@/components/ui/form-dialog';
import {CorrectionFields} from '@/components/stock/correction-fields';
import type {ManagementData} from '@/lib/management/schema';
import type {Animal} from '@/lib/db/types';
export function BirthCorrection({cycle,animals}:{cycle:ManagementData['ciclos'][number];animals:Animal[]}){
 if(cycle.estado!=='PARIDA'||!cycle.version)return null;
 const versions=Object.fromEntries(cycle.crias.map(child=>[child.animal_id,animals.find(animal=>animal.id===child.animal_id)?.server_updated_at??0]));
 return <FormDialog title="Corregir un parto registrado por error" trigger="Corregir parto completo" triggerVariant="outline" action={reverseBirth}>
  <input type="hidden" name="id" value={cycle.id}/><input type="hidden" name="expected_version" value={cycle.version}/>
  <input type="hidden" name="crias_version" value={JSON.stringify(versions)}/>
  <p>Revierte juntas las {cycle.crias.length} crías y restaura el estado preñado anterior del ciclo. No permite crías destetadas, vendidas, tratadas o con hechos posteriores.</p>
  <CorrectionFields/><p>Conserva las fichas anuladas y sus identidades. No registra devoluciones de dinero ni borra el parto original del historial.</p>
 </FormDialog>;
}
