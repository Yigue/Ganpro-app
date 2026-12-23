import {useEffect, useState} from 'react';
import {useDatabase} from '@shared/hooks/useDatabase';
import {nativeUserMessage, NativeValidationError} from '@shared/utils/nativeUserMessage';
import {AnimalRepository} from '@data/repositories/AnimalRepository';
import {SanidadRepository, type WithdrawalDetail} from '@data/repositories/SanidadRepository';
import type AnimalModel from '@data/models/AnimalModel';
import type LoteModel from '@data/models/LoteModel';
interface Snapshot {
  rfid: string;
  animal: AnimalModel | null;
  lotes: LoteModel[];
  withdrawal: WithdrawalDetail | null;
  loading: boolean;
  error: string | null;
}
const empty = (rfid: string): Snapshot => ({rfid, animal: null, lotes: [], withdrawal: null, loading: true, error: null});
/** Never operate on a previous animal, or treat an unreadable withdrawal as no withdrawal. */
export function useEventAnimalData(visible: boolean, rfid: string) {
  const database = useDatabase();
  const [data, setData] = useState<Snapshot>(() => empty(rfid));
  useEffect(() => {
    let current = true;
    setData(empty(rfid));
    if (visible) {
      void (async () => {
        const [animal, lotes] = await Promise.all([
          new AnimalRepository(database).findByRfid(rfid), database.get<LoteModel>('lotes').query().fetch(),
        ]);
        if (!animal) throw new NativeValidationError('La caravana ya no identifica un animal disponible. Cerrá y repetí la lectura.');
        const withdrawal = await new SanidadRepository(database).getCarenciaActivaDetalle(animal.id);
        if (current) setData({rfid, animal, lotes, withdrawal, loading: false, error: null});
      })().catch((error: unknown) => {
        if (current) setData({...empty(rfid), loading: false,
          error: nativeUserMessage(error, 'event.load-animal', 'No se pudo consultar la ficha y el retiro del animal.')});
      });
    }
    return () => { current = false; };
  }, [visible, rfid, database]);
  return visible && data.rfid === rfid ? data : empty(rfid);
}
