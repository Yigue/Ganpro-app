import {useCallback, useEffect, useRef} from 'react';
import {AnimalRepository} from '@data/repositories/AnimalRepository';
import {useScanStore} from '@store/scanStore';
import {useDatabase} from '@shared/hooks/useDatabase';
import {useHapticFeedback} from '@shared/hooks/useHapticFeedback';
import {useSoundFeedback} from '@shared/hooks/useSoundFeedback';
import {recordNativeFailure} from '@shared/utils/nativeFailure';

/** Queue captures survive navigation; a delayed individual lookup cannot reopen a form. */
export function useRfidLookup(enabled: boolean) {
  const database = useDatabase();
  const {triggerSuccess, triggerError} = useHapticFeedback();
  const {playSuccess, playError} = useSoundFeedback();
  const active = useRef(enabled);
  const sequence = useRef(0);
  if (active.current !== enabled) sequence.current++;
  active.current = enabled;
  const timer = useRef<ReturnType<typeof setTimeout> | null>(null);
  useEffect(() => {
    active.current = enabled;
    return () => {
      active.current = false;
      sequence.current++;
      if (timer.current) clearTimeout(timer.current);
    };
  }, [enabled]);
  const lookup = useCallback(async (rfid: string) => {
    const state = useScanStore.getState();
    const batch = state.batchMode && state.sessionActive;
    const request = ++sequence.current;
    const current = () => active.current && sequence.current === request;
    if (batch) {
      const previous = state.queue.find(item => item.rfid === rfid);
      if (previous && (previous.animalId !== undefined || previous.status === 'processed' || previous.status === 'loading')) return;
      state.enqueueLoading(rfid);
      if (previous) state.hydrateQueueItem(rfid, {status: 'loading', error: undefined});
    } else {
      state.setRfid(rfid);
      state.setScanError(null);
      state.setPhase('scanning');
    }
    try {
      const animal = await new AnimalRepository(database).findByRfid(rfid);
      if (batch) {
        state.hydrateQueueItem(rfid, animal ? {
          status: 'pending', animalId: animal.id, categoria: animal.categoria, estado: animal.estado, error: undefined,
        } : {status: 'pending_registration', error: undefined});
      } else {
        if (!current()) return;
        state.setPhase(animal ? 'found' : 'not_found');
        if (timer.current) clearTimeout(timer.current);
        timer.current = setTimeout(() => {
          if (current()) (animal ? state.openEventSheet : state.openRegistrationModal)();
        }, 50);
      }
      if (!active.current) return;
      if (animal) { triggerSuccess(); void playSuccess(); }
      else { triggerError(); void playError(); }
    } catch (error) {
      const reference = recordNativeFailure(error, 'rfid.lookup');
      const message = `No se pudo consultar el inventario. Conservá la lectura y reintentá. Referencia: ${reference}`;
      if (batch) state.hydrateQueueItem(rfid, {status: 'pending', error: message});
      else if (current()) { state.setScanError(message); state.setPhase('error'); }
      if (active.current) triggerError();
    }
  }, [database, triggerSuccess, triggerError, playSuccess, playError]);
  useEffect(() => {
    const state = useScanStore.getState();
    if (!enabled || !state.batchMode || !state.sessionActive) return;
    // An interrupted lookup is persisted as pending, never assumed to be an unknown animal.
    for (const item of state.queue) {
      if (item.status === 'pending' && !item.animalId && !item.error) void lookup(item.rfid);
    }
  }, [enabled, lookup]);
  return lookup;
}
