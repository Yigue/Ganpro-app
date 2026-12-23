import {act, renderHook} from '@testing-library/react-native';
const mockFind = jest.fn(), mockWithdrawal = jest.fn();
const mockDatabase = {get: () => ({query: () => ({fetch: async () => []})})};
jest.mock('@shared/hooks/useDatabase', () => ({useDatabase: () => mockDatabase}));
jest.mock('@data/repositories/AnimalRepository', () => ({AnimalRepository: jest.fn(() => ({findByRfid: mockFind}))}));
jest.mock('@data/repositories/SanidadRepository', () => ({SanidadRepository: jest.fn(() => ({getCarenciaActivaDetalle: mockWithdrawal}))}));
jest.mock('@shared/utils/nativeFailure', () => ({recordNativeFailure: jest.fn(() => 'load-reference')}));
import {useEventAnimalData} from '../useEventAnimalData';
beforeEach(() => {mockFind.mockReset(); mockWithdrawal.mockReset(); mockWithdrawal.mockResolvedValue(null);});
it('clears the previous animal immediately and ignores its delayed lookup result', async () => {
  let resolveOld!: (animal: {id: string}) => void;
  mockFind.mockReturnValueOnce(new Promise(resolve => {resolveOld = resolve;})).mockResolvedValueOnce({id: 'new'});
  const {result, rerender} = renderHook(({rfid}: {rfid: string}) => useEventAnimalData(true, rfid), {initialProps: {rfid: 'OLD0001'}});
  rerender({rfid: 'NEW0002'});
  expect(result.current.animal).toBeNull();
  await act(async () => {await Promise.resolve(); await Promise.resolve();});
  expect(result.current.animal?.id).toBe('new');
  await act(async () => {resolveOld({id: 'old'});});
  expect(result.current.animal?.id).toBe('new');
});
it('does not enable an animal when its withdrawal cannot be read', async () => {
  mockFind.mockResolvedValue({id: 'animal'});
  mockWithdrawal.mockRejectedValue(new Error('SQL credentials secret'));
  const {result} = renderHook(() => useEventAnimalData(true, 'TAG0001'));
  await act(async () => {await Promise.resolve(); await Promise.resolve();});
  expect(result.current.animal).toBeNull(); expect(result.current.error).toContain('load-reference');
  expect(JSON.stringify(result.current)).not.toContain('SQL');
});
it('requires a fresh lookup after dismissing and reopening the same caravana', async () => {
  mockFind.mockResolvedValueOnce({id: 'animal'});
  const {result, rerender} = renderHook(({visible}: {visible: boolean}) => useEventAnimalData(visible, 'TAG0001'), {initialProps: {visible: true}});
  await act(async () => {await Promise.resolve(); await Promise.resolve();});
  expect(result.current.animal?.id).toBe('animal');
  rerender({visible: false}); mockFind.mockReturnValueOnce(new Promise(() => undefined)); rerender({visible: true});
  expect(result.current.animal).toBeNull(); expect(result.current.loading).toBe(true);
});
