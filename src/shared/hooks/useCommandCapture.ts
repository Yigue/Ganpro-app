import {useCallback, useEffect, useRef} from 'react';
import {Alert} from 'react-native';
import {nativeUserMessage} from '@shared/utils/nativeUserMessage';
import {randomUUID} from 'expo-crypto';
export interface CommandCapture {key: string; fecha: number}
/** One explicit form session, one identity/date across retries; callbacks run only once at a time. */
export function useCommandCapture(session: string | boolean) {
  const identity = useRef<CommandCapture | null>(null);
  const locked = useRef(false);
  useEffect(() => {identity.current = null;}, [session]);
  return useCallback(async (task: (capture: CommandCapture) => Promise<void>): Promise<void> => {
    if (locked.current) return;
    locked.current = true;
    try {
      const capture = identity.current ??= {key: randomUUID(), fecha: Date.now()};
      await task(capture);
    } catch (cause) {
      Alert.alert('Revisá la captura', nativeUserMessage(cause, 'command.capture', 'No se pudo completar la captura. Revisá los pendientes.'));
    } finally {locked.current = false;}
  }, []);
}
