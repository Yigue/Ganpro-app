import {useCallback, useEffect, useRef} from 'react';
import {AppState, type TextInput} from 'react-native';
import {useSettingsStore} from '@store/settingsStore';

/** Only the visible scanner owns HID focus. Forms retain their normal keyboard. */
export function useHidFocus(enabled: boolean) {
  const inputRef = useRef<TextInput>(null);
  const active = useRef(enabled);
  active.current = enabled;
  const automatic = useSettingsStore(state => state.autoFocusRFID);
  const timer = useRef<ReturnType<typeof setTimeout> | null>(null);
  const cancel = useCallback(() => {
    if (timer.current) clearTimeout(timer.current);
    timer.current = null;
  }, []);
  const ensureFocus = useCallback(() => {
    cancel();
    if (!active.current) return;
    timer.current = setTimeout(() => {
      if (active.current && AppState.currentState === 'active') inputRef.current?.focus();
    }, 100);
  }, [cancel]);
  const onBlur = useCallback(() => {
    if (automatic) ensureFocus();
  }, [automatic, ensureFocus]);
  useEffect(() => {
    if (enabled && automatic) ensureFocus();
    if (!enabled) inputRef.current?.blur();
    const listener = AppState.addEventListener('change', state => {
      if (state === 'active' && automatic) ensureFocus();
      else cancel();
    });
    return () => { cancel(); listener.remove(); };
  }, [enabled, automatic, ensureFocus, cancel]);
  useEffect(() => {
    active.current = enabled;
    return () => { active.current = false; cancel(); };
  }, [enabled, cancel]);
  return {inputRef, ensureFocus, onBlur};
}
