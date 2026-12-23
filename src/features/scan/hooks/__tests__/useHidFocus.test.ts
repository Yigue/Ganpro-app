import {act, renderHook} from '@testing-library/react-native';
import {AppState, Keyboard, type TextInput} from 'react-native';
let mockAutomatic = true;
jest.mock('@store/settingsStore', () => ({useSettingsStore: (select: (s: {autoFocusRFID: boolean}) => unknown) => select({autoFocusRFID: mockAutomatic})}));
import {useHidFocus} from '../useHidFocus';
describe('HID focus ownership', () => {
  beforeEach(() => { jest.useFakeTimers(); mockAutomatic = true; AppState.currentState = 'active'; });
  afterEach(() => { jest.useRealTimers(); jest.restoreAllMocks(); });
  function scanner(enabled = true) {
    const hook = renderHook(({active}: {active: boolean}) => useHidFocus(active), {initialProps: {active: enabled}});
    const input = {focus: jest.fn(), blur: jest.fn()};
    hook.result.current.inputRef.current = input as unknown as TextInput;
    return {...hook, input};
  }
  it('focuses the scanner without dismissing the global keyboard', () => {
    const dismiss = jest.spyOn(Keyboard, 'dismiss'); const {input} = scanner();
    act(() => jest.advanceTimersByTime(100));
    expect(input.focus).toHaveBeenCalledTimes(1); expect(input.blur).not.toHaveBeenCalled();
    expect(dismiss).not.toHaveBeenCalled();
  });
  it('cancels a pending focus when a form or another tab takes ownership', () => {
    const {result, input, rerender} = scanner();
    act(() => {result.current.onBlur();}); rerender({active: false});
    act(() => { result.current.ensureFocus(); jest.advanceTimersByTime(200); });
    expect(input.focus).not.toHaveBeenCalled(); expect(input.blur).toHaveBeenCalledTimes(1);
  });
  it('respects disabled autofocus while retaining explicit manual focus', () => {
    mockAutomatic = false; const {result, input} = scanner();
    act(() => {result.current.onBlur(); jest.advanceTimersByTime(200);});
    expect(input.focus).not.toHaveBeenCalled();
    act(() => {result.current.ensureFocus(); jest.advanceTimersByTime(100);});
    expect(input.focus).toHaveBeenCalledTimes(1);
  });
  it('cancels focus after unmount and while Android is in the background', () => {
    const {result, input, unmount} = scanner();
    AppState.currentState = 'background';
    act(() => {result.current.ensureFocus(); jest.advanceTimersByTime(100);});
    expect(input.focus).not.toHaveBeenCalled();
    AppState.currentState = 'active'; act(() => {result.current.ensureFocus();}); unmount();
    act(() => jest.advanceTimersByTime(100)); expect(input.focus).not.toHaveBeenCalled();
  });
  it('reactivates native focus after a disabled screen becomes the active session', () => {
    const {input, rerender} = scanner(false);
    rerender({active: true});
    act(() => jest.advanceTimersByTime(100));
    expect(input.focus).toHaveBeenCalledTimes(1);
  });

  it('reports readiness only after Android confirms native focus and pauses it for forms', () => {
    const {result, rerender} = scanner();
    expect(result.current.isReady).toBe(false);
    act(() => {result.current.onFocus();});
    expect(result.current.isReady).toBe(true);
    rerender({active: false});
    expect(result.current.isReady).toBe(false);
    act(() => {result.current.onFocus();});
    rerender({active: true});
    expect(result.current.isReady).toBe(false);
  });

});
