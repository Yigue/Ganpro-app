import {useCallback, useRef} from 'react';
import {useScanRecovery, useScanStore} from '@store/scanStore';
import {normalizeRfid, isValidRfid} from '@shared/utils/rfidUtils';
import {useHidFocus} from './useHidFocus';
import {useRfidLookup} from './useRfidLookup';

/** HID readers send an identifier as text followed by Enter; never convert it to a number. */
export function useRFIDScanner(enabled = true) {
  const focus = useHidFocus(enabled);
  const lookup = useRfidLookup(enabled);
  const seen = useRef(new Map<string, number>());
  const processRfid = useCallback((raw: string) => {
    if (!enabled || !useScanRecovery.getState().ready) return;
    const rfid = normalizeRfid(raw);
    if (!rfid) return; // CR/LF readers can submit an empty second terminator.
    if (!isValidRfid(rfid)) {
      const state = useScanStore.getState();
      state.setScanError('La lectura no tiene un identificador válido. Reintentá y revisá que el lector envíe la caravana completa y Enter.');
      state.setPhase('error');
      return;
    }
    useScanStore.getState().setScanError(null);
    const now = Date.now();
    const window = useScanStore.getState().hardwareMode === 'continuous' ? 3000 : 300;
    const previous = seen.current.get(rfid);
    if (previous !== undefined && now >= previous && now - previous < window) return;
    for (const [id, time] of seen.current) {
      if (now < time || now - time >= 3000) seen.current.delete(id);
    }
    seen.current.set(rfid, now);
    void lookup(rfid);
  }, [enabled, lookup]);
  const onSubmitEditing = useCallback((event: {nativeEvent: {text: string}}) => {
    focus.inputRef.current?.clear();
    processRfid(event.nativeEvent.text);
  }, [focus.inputRef, processRfid]);
  const injectMock = useCallback((rfid = 'MOCK-0001-TEST') => {
    processRfid(rfid);
    focus.ensureFocus();
  }, [processRfid, focus.ensureFocus]);
  return {...focus, onSubmitEditing, injectMock};
}
