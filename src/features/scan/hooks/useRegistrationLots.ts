import {useEffect, useState} from 'react';
import {useDatabase} from '@shared/hooks/useDatabase';
import type LoteModel from '@data/models/LoteModel';
import {recordNativeFailure} from '@shared/utils/nativeFailure';
export interface RegistrationLot {id: string; nombre: string}
export function useRegistrationLots(visible: boolean) {
  const database = useDatabase();
  const [lots, setLots] = useState<RegistrationLot[]>([]);
  const [error, setError] = useState<string | null>(null);
  useEffect(() => {
    let current = true;
    if (visible) {
      setError(null);
      void database.get<LoteModel>('lotes').query().fetch().then(rows => {
        if (current) setLots(rows.map(({id, nombre}) => ({id, nombre})));
      }).catch((failure: unknown) => {
        const reference = recordNativeFailure(failure, 'registration.lots');
        if (current) { setLots([]); setError(`No se pudieron consultar los lotes. Referencia: ${reference}`); }
      });
    }
    return () => { current = false; };
  }, [database, visible]);
  return {lots, error};
}
