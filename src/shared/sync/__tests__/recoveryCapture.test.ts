import AsyncStorage from '@react-native-async-storage/async-storage';
import {Alert, Share} from 'react-native';
jest.mock('@store/commandQueueStore', () => ({useCommandQueue: {getState: () => ({commands: [
  {id: 'pending', status: 'pending'}, {id: 'done', status: 'confirmed'}, {id: 'review', status: 'review'},
]})}}));
jest.mock('@store/scanStore', () => ({useScanStore: {getState: () => ({queue: [{rfid: '000012345678901', captureId: 'stable-capture'}]})}}));
jest.mock('@shared/utils/nativeFailure', () => ({recordNativeFailure: jest.fn(() => 'export-reference')}));
import {shareRecoveryCapture} from '../recoveryCapture';
afterEach(() => jest.restoreAllMocks());
it('exports preserved readings and unresolved commands without SQLite or settings credentials', async () => {
  jest.spyOn(AsyncStorage, 'getItem').mockResolvedValue('{"original":"session"}');
  const remove = jest.spyOn(AsyncStorage, 'removeItem');
  const share = jest.spyOn(Share, 'share').mockResolvedValue({action: Share.dismissedAction});
  await shareRecoveryCapture();
  const payload: unknown = JSON.parse(String(share.mock.calls[0][0].message));
  expect(payload).toEqual({legacyRations: '{"original":"session"}', version: 1, commands: [{id: 'pending', status: 'pending'}, {id: 'review', status: 'review'}],
    readings: [{rfid: '000012345678901', captureId: 'stable-capture'}], storedSession: '{"original":"session"}'});
  expect(remove).not.toHaveBeenCalled();
});
it('keeps export failures safe and preserves the source for retry', async () => {
  jest.spyOn(AsyncStorage, 'getItem').mockRejectedValue(new Error('SELECT secret credentials'));
  const alert = jest.spyOn(Alert, 'alert'); const share = jest.spyOn(Share, 'share');
  await shareRecoveryCapture();
  expect(alert).toHaveBeenCalledWith('Copia de capturas', expect.stringContaining('export-reference'));
  expect(JSON.stringify(alert.mock.calls)).not.toContain('SELECT'); expect(share).not.toHaveBeenCalled();
});
