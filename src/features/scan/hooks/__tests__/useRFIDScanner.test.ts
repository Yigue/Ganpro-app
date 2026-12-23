import {renderHook, act} from '@testing-library/react-native';
const mockFetch = jest.fn();
const mockSetRfid = jest.fn(), mockSetPhase = jest.fn(), mockSetScanError = jest.fn();
const mockOpenRegistrationModal = jest.fn(), mockOpenEventSheet = jest.fn();
const mockHydrate = jest.fn(), mockEnqueue = jest.fn();
const mockState = {
  setRfid: mockSetRfid, setPhase: mockSetPhase, setScanError: mockSetScanError,
  openRegistrationModal: mockOpenRegistrationModal, openEventSheet: mockOpenEventSheet,
  hydrateQueueItem: mockHydrate, enqueueLoading: mockEnqueue,
  hardwareMode: 'single', batchMode: false, sessionActive: false,
  queue: [] as {rfid: string; status: string; animalId?: string}[],
};
jest.mock('@shared/hooks/useDatabase', () => ({useDatabase: () => ({
  get: () => ({query: () => ({fetch: mockFetch})}),
})}));
jest.mock('@store/scanStore', () => ({
  useScanRecovery: {getState: () => ({ready: true})}, useScanStore: {getState: () => mockState},
}));
jest.mock('../useHidFocus', () => ({useHidFocus: () => ({inputRef: {current: null}, ensureFocus: jest.fn()})}));
jest.mock('@shared/hooks/useHapticFeedback', () => ({useHapticFeedback: () => ({triggerSuccess: jest.fn(), triggerError: jest.fn()})}));
jest.mock('@shared/hooks/useSoundFeedback', () => ({useSoundFeedback: () => ({playSuccess: jest.fn(), playError: jest.fn()})}));
jest.mock('@shared/utils/nativeFailure', () => ({recordNativeFailure: jest.fn(() => 'safe-reference')}));
import {useRFIDScanner} from '../useRFIDScanner';
const submit = (scan: ReturnType<typeof useRFIDScanner>, text: string) => act(async () => {
  scan.onSubmitEditing({nativeEvent: {text}});
});
describe('HID capture', () => {
  beforeEach(() => {
    jest.clearAllMocks(); jest.useFakeTimers(); mockFetch.mockReset();
    Object.assign(mockState, {hardwareMode: 'single', batchMode: false, sessionActive: false, queue: []});
  });
  afterEach(() => jest.useRealTimers());
  it('ignores invalid and disabled input', async () => {
    const {result, rerender} = renderHook(({enabled}: {enabled: boolean}) => useRFIDScanner(enabled), {initialProps: {enabled: true}});
    await submit(result.current, 'A1');
    expect(mockSetScanError).toHaveBeenCalledWith(expect.stringContaining('lectura no tiene'));
    mockSetScanError.mockClear();
    rerender({enabled: false}); await submit(result.current, 'AR123456');
    expect(mockFetch).not.toHaveBeenCalled();
    expect(mockSetScanError).not.toHaveBeenCalled();
  });
  it('preserves leading zeros and opens the matching animal', async () => {
    mockFetch.mockResolvedValue([{id: 'animal'}]);
    const {result} = renderHook(() => useRFIDScanner());
    await submit(result.current, '000012345678901\r\n');
    act(() => jest.advanceTimersByTime(50));
    expect(mockSetRfid).toHaveBeenCalledWith('000012345678901');
    expect(mockSetPhase).toHaveBeenCalledWith('found');
    expect(mockOpenEventSheet).toHaveBeenCalledTimes(1);
  });
  it('offers registration only after a successful lookup with no match', async () => {
    mockFetch.mockResolvedValue([]);
    const {result} = renderHook(() => useRFIDScanner());
    await submit(result.current, 'AR999999'); act(() => jest.advanceTimersByTime(50));
    expect(mockOpenRegistrationModal).toHaveBeenCalledTimes(1);
  });
  it('filters repeated tags but accepts a different tag immediately', async () => {
    mockFetch.mockResolvedValue([{id: 'animal'}]);
    const {result} = renderHook(() => useRFIDScanner());
    await submit(result.current, 'AR123456'); await submit(result.current, 'AR123456');
    await submit(result.current, 'AR654321');
    expect(mockFetch).toHaveBeenCalledTimes(2);
    act(() => jest.advanceTimersByTime(301)); await submit(result.current, 'AR123456');
    expect(mockFetch).toHaveBeenCalledTimes(3);
  });
  it('uses a three-second per-tag window for a continuous reader', async () => {
    mockState.hardwareMode = 'continuous'; mockFetch.mockResolvedValue([{id: 'animal'}]);
    const {result} = renderHook(() => useRFIDScanner());
    await submit(result.current, 'AR123456');
    act(() => jest.advanceTimersByTime(500)); await submit(result.current, 'AR123456');
    await submit(result.current, 'AR654321'); expect(mockFetch).toHaveBeenCalledTimes(2);
    act(() => jest.advanceTimersByTime(2501)); await submit(result.current, 'AR123456');
    expect(mockFetch).toHaveBeenCalledTimes(3);
  });
  it('does not open a late modal after leaving the scanner', async () => {
    let resolve!: (rows: {id: string}[]) => void;
    mockFetch.mockReturnValue(new Promise(r => {resolve = r;}));
    const {result, rerender} = renderHook(({enabled}: {enabled: boolean}) => useRFIDScanner(enabled), {initialProps: {enabled: true}});
    await submit(result.current, 'AR123456'); rerender({enabled: false});
    await act(async () => {resolve([{id: 'animal'}]);}); act(() => jest.advanceTimersByTime(100));
    expect(mockOpenEventSheet).not.toHaveBeenCalled(); expect(mockSetPhase).not.toHaveBeenCalledWith('found');
  });
  it('never confuses a database failure with an unregistered animal', async () => {
    mockFetch.mockRejectedValue(new Error('SELECT secret FROM database'));
    const {result} = renderHook(() => useRFIDScanner());
    await submit(result.current, 'AR123456'); act(() => jest.advanceTimersByTime(100));
    expect(mockSetPhase).toHaveBeenCalledWith('error'); expect(mockOpenRegistrationModal).not.toHaveBeenCalled();
    expect(mockSetScanError).toHaveBeenLastCalledWith(expect.stringContaining('safe-reference'));
    expect(JSON.stringify(mockSetScanError.mock.calls)).not.toContain('SELECT');
  });
  it('does not change an already processed queue entry when it is read again', async () => {
    Object.assign(mockState, {batchMode: true, sessionActive: true, queue: [{rfid: 'AR123456', status: 'processed', animalId: 'animal'}]});
    const {result} = renderHook(() => useRFIDScanner()); await submit(result.current, 'AR123456');
    expect(mockFetch).not.toHaveBeenCalled(); expect(mockHydrate).not.toHaveBeenCalled();
  });
  it('finishes hydrating a captured queue entry after navigation', async () => {
    Object.assign(mockState, {batchMode: true, sessionActive: true});
    let resolve!: (rows: {id: string}[]) => void;
    mockFetch.mockReturnValue(new Promise(r => {resolve = r;}));
    const {result, rerender} = renderHook(({enabled}: {enabled: boolean}) => useRFIDScanner(enabled), {initialProps: {enabled: true}});
    await submit(result.current, 'AR123456'); rerender({enabled: false});
    await act(async () => {resolve([{id: 'animal'}]);});
    expect(mockHydrate).toHaveBeenCalledWith('AR123456', expect.objectContaining({status: 'pending', animalId: 'animal'}));
  });
  it('rechecks an interrupted persisted lookup without classifying it as a new animal', async () => {
    Object.assign(mockState, {batchMode: true, sessionActive: true, queue: [{rfid: '000012345678901', status: 'pending'}]});
    mockFetch.mockResolvedValue([{id: 'existing-animal'}]);
    renderHook(() => useRFIDScanner());
    await act(async () => {await Promise.resolve();});
    expect(mockHydrate).toHaveBeenCalledWith('000012345678901', expect.objectContaining({status: 'pending', animalId: 'existing-animal'}));
    expect(mockHydrate).not.toHaveBeenCalledWith(expect.anything(), expect.objectContaining({status: 'pending_registration'}));
  });

  it('ignores a second empty CR/LF terminator without erasing the accepted reading state', async () => {
    mockFetch.mockResolvedValue([{id: 'animal'}]);
    const {result} = renderHook(() => useRFIDScanner());
    await submit(result.current, '000012345678901');
    const messages = mockSetScanError.mock.calls.length;
    await submit(result.current, '\r\n'); await submit(result.current, '');
    expect(mockFetch).toHaveBeenCalledTimes(1);
    expect(mockSetScanError.mock.calls).toHaveLength(messages);
    expect(mockSetPhase).not.toHaveBeenCalledWith('error');
  });

});
