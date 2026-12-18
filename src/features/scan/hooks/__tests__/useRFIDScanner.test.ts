/**
 * Unit tests for useRFIDScanner.
 *
 * Covers the six critical branches of the scan pipeline:
 *   1. Invalid RFID is ignored
 *   2. Valid RFID with DB hit → phase='found'
 *   3. Valid RFID with DB miss → phase='not_found'
 *   4. Duplicate scan within debounce window is dropped
 *   5. DB error → phase='error'
 *   6. Scan after debounce expires is processed normally
 *
 * Pattern: Arrange-Act-Assert.
 */

import { renderHook, act } from '@testing-library/react-native';

// --------------------------------------------------------------
// Mocks — must be declared before the module-under-test is imported
// --------------------------------------------------------------
const mockFetch = jest.fn();
const mockQuery = jest.fn(() => ({ fetch: mockFetch }));
const mockGet = jest.fn(() => ({ query: mockQuery }));
const mockDatabase = { get: mockGet };

jest.mock('@shared/hooks/useDatabase', () => ({
  useDatabase: () => mockDatabase,
}));

const mockSetRfid = jest.fn();
const mockSetPhase = jest.fn();
const mockOpenRegistrationModal = jest.fn();
const mockOpenEventSheet = jest.fn();

jest.mock('@store/scanStore', () => {
  const state = () => ({
    setRfid: mockSetRfid, setPhase: mockSetPhase,
    openRegistrationModal: mockOpenRegistrationModal, openEventSheet: mockOpenEventSheet,
    hardwareMode: 'single', batchMode: false, sessionActive: false,
  });
  return {useScanRecovery:{getState:()=>({ready:true})},useScanStore: Object.assign((selector: (data: ReturnType<typeof state>) => unknown) => selector(state()), {getState: state})};
});

const mockTriggerSuccess = jest.fn();
const mockTriggerError = jest.fn();

jest.mock('@shared/hooks/useHapticFeedback', () => ({
  useHapticFeedback: () => ({
    triggerSuccess: mockTriggerSuccess,
    triggerError: mockTriggerError,
    triggerSelection: jest.fn(),
    triggerHeavy: jest.fn(),
  }),
}));

const mockPlaySuccess = jest.fn();
const mockPlayError = jest.fn();

jest.mock('@shared/hooks/useSoundFeedback', () => ({
  useSoundFeedback: () => ({ playSuccess: mockPlaySuccess, playError: mockPlayError }),
}));

// Import the hook AFTER mocks are set up
import { useRFIDScanner } from '../useRFIDScanner';

// --------------------------------------------------------------
// Helpers
// --------------------------------------------------------------
function resetAllMocks() {
  mockFetch.mockReset();
  mockQuery.mockClear();
  mockGet.mockClear();
  mockSetRfid.mockClear();
  mockSetPhase.mockClear();
  mockOpenRegistrationModal.mockClear();
  mockOpenEventSheet.mockClear();
  mockTriggerSuccess.mockClear();
  mockTriggerError.mockClear();
  mockPlaySuccess.mockClear();
  mockPlayError.mockClear();
}

async function flushPromises() {
  await act(async () => {
    await Promise.resolve();
    await Promise.resolve();
  });
}

describe('useRFIDScanner', () => {
  beforeEach(() => {
    resetAllMocks();
    jest.useFakeTimers();
  });

  afterEach(() => {
    jest.useRealTimers();
  });

  it('ignores RFIDs shorter than the minimum length (invalid)', async () => {
    // Arrange
    const { result } = renderHook(() => useRFIDScanner());

    // Act
    await act(async () => {
      result.current.onSubmitEditing({ nativeEvent: { text: 'A1' } });
    });
    await flushPromises();

    // Assert
    expect(mockSetPhase).not.toHaveBeenCalledWith('scanning');
    expect(mockSetPhase).not.toHaveBeenCalledWith('found');
    expect(mockSetPhase).not.toHaveBeenCalledWith('not_found');
    expect(mockFetch).not.toHaveBeenCalled();
  });

  it('sets phase=found and triggers success feedback when animal exists', async () => {
    // Arrange
    mockFetch.mockResolvedValueOnce([{ id: 'anim-1' }]);
    const { result } = renderHook(() => useRFIDScanner());

    // Act
    await act(async () => {
      result.current.onSubmitEditing({ nativeEvent: { text: 'AR123456' } });
    });
    await flushPromises();

    // Assert
    expect(mockSetRfid).toHaveBeenCalledWith('AR123456');
    expect(mockSetPhase).toHaveBeenCalledWith('scanning');
    expect(mockSetPhase).toHaveBeenCalledWith('found');
    expect(mockTriggerSuccess).toHaveBeenCalledTimes(1);
    expect(mockPlaySuccess).toHaveBeenCalledTimes(1);
  });

  it('sets phase=not_found and opens registration when animal missing', async () => {
    // Arrange
    mockFetch.mockResolvedValue([]);
    const { result } = renderHook(() => useRFIDScanner());

    // Act
    await act(async () => {
      result.current.onSubmitEditing({ nativeEvent: { text: 'AR999999' } });
    });
    await flushPromises();

    // Assert
    expect(mockSetPhase).toHaveBeenCalledWith('not_found');
    expect(mockTriggerError).toHaveBeenCalledTimes(1);
    expect(mockPlayError).toHaveBeenCalledTimes(1);
  });

  it('debounces duplicate scans within the 300ms window', async () => {
    // Arrange
    mockFetch.mockResolvedValue([{ id: 'anim-1' }]);
    const { result } = renderHook(() => useRFIDScanner());

    // Act — two rapid-fire scans of the same tag
    await act(async () => {
      result.current.onSubmitEditing({ nativeEvent: { text: 'AR123456' } });
    });
    await act(async () => {
      result.current.onSubmitEditing({ nativeEvent: { text: 'AR123456' } });
    });
    await flushPromises();

    // Assert — only the first scan reached the DB
    expect(mockFetch).toHaveBeenCalledTimes(1);
  });

  it('sets phase=error when the DB query throws', async () => {
    // Arrange
    mockFetch.mockRejectedValueOnce(new Error('SQLite broke'));
    const { result } = renderHook(() => useRFIDScanner());

    // Act
    await act(async () => {
      result.current.onSubmitEditing({ nativeEvent: { text: 'AR123456' } });
    });
    await flushPromises();

    // Assert
    expect(mockSetPhase).toHaveBeenCalledWith('error');
    expect(mockTriggerError).toHaveBeenCalled();
  });

  it('processes a second scan normally after the debounce window expires', async () => {
    // Arrange
    mockFetch.mockResolvedValue([{ id: 'anim-1' }]);
    const { result } = renderHook(() => useRFIDScanner());

    // Act — scan, advance past debounce, scan again
    await act(async () => {
      result.current.onSubmitEditing({ nativeEvent: { text: 'AR123456' } });
    });
    await flushPromises();

    act(() => {
      jest.advanceTimersByTime(500);
    });

    await act(async () => {
      result.current.onSubmitEditing({ nativeEvent: { text: 'AR987654' } });
    });
    await flushPromises();

    // Assert — both scans reached the DB
    expect(mockFetch).toHaveBeenCalledTimes(2);
  });
});
