import {useCallback, useEffect, useRef, useState} from 'react';
import {useDatabase} from '@shared/hooks/useDatabase';
import {AnimalRepository} from '@data/repositories/AnimalRepository';
import {nativeUserMessage, NativeValidationError} from '@shared/utils/nativeUserMessage';
import type {TreatmentAnimal} from '../model/treatment';

/** A late RFID lookup must never replace the animal selected by a newer reading. */
export function useTreatmentAnimal(visible: boolean, initialRfid = '') {
  const database = useDatabase();
  const [rfid, setInput] = useState(initialRfid);
  const [animal, setAnimal] = useState<TreatmentAnimal | null>(null);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const request = useRef(0);
  const currentRfid = useRef(initialRfid);
  const lookup = useCallback(async (value = currentRfid.current) => {
    const id = ++request.current;
    setAnimal(null); setError(null);
    if (!value.trim()) {setLoading(false); return;}
    setLoading(true);
    try {
      const found = await new AnimalRepository(database).findByRfid(value);
      if (!found || found.estado !== 'ACTIVO') throw new NativeValidationError('La caravana no identifica un animal activo.');
      if (request.current === id) setAnimal({id: found.id, label: found.idCaravana.trim() ? found.idCaravana : value,
        categoria: found.categoria, sexo: found.sexo, estado: found.estado});
    } catch (cause) {
      if (request.current === id) setError(nativeUserMessage(cause, 'health.lookup', 'No se pudo consultar el animal.'));
    } finally {
      if (request.current === id) setLoading(false);
    }
  }, [database]);
  useEffect(() => {
    currentRfid.current = initialRfid;
    setInput(initialRfid); setAnimal(null); setError(null); setLoading(false);
    if (visible && initialRfid) void lookup(initialRfid);
    return () => {request.current++;};
  }, [visible, initialRfid, lookup]);
  return {rfid, animal, loading, error, lookup,
    setRfid: (value: string) => {
      request.current++; currentRfid.current = value;
      setInput(value); setAnimal(null); setError(null); setLoading(false);
    },
  };
}
