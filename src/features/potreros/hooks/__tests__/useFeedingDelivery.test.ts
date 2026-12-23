import {act, renderHook} from '@testing-library/react-native';
import {Alert} from 'react-native';
const mockEnqueue = jest.fn();
const mockDatabase = {get: (table: string) => ({query: () => ({fetch: async () => {
  if (table === 'raciones') return [{id: 'recipe', nombre: 'Mezcla', formulaVersion: 7}];
  if (table === 'animals') return [{id: 'animal', loteId: 'lot', potreroId: 'paddock'}];
  return [{id: table === 'lotes' ? 'lot' : 'paddock', nombre: table}];
}})})};
jest.mock('@shared/hooks/useDatabase', () => ({useDatabase: () => mockDatabase}));
jest.mock('@store/commandQueueStore', () => ({useCommandQueue: {getState: () => ({enqueue: mockEnqueue})}}));
jest.mock('@shared/utils/nativeFailure', () => ({recordNativeFailure: jest.fn(() => 'delivery-reference')}));
import {useFeedingDelivery} from '../useFeedingDelivery';
afterEach(() => jest.restoreAllMocks());
async function prepare() {
  const close = jest.fn();
  const hook = renderHook(() => useFeedingDelivery(true, close));
  await act(async () => {await Promise.resolve();});
  act(() => {hook.result.current.setRecipe('recipe'); hook.result.current.setTarget(hook.result.current.targets[0].id);});
  return {...hook, close};
}
it('captures 1,5 as 1.5 total as-fed kg with lot, actual paddock, recipe and effective date', async () => {
  mockEnqueue.mockResolvedValue('stable-delivery'); jest.spyOn(Alert, 'alert');
  const {result, close} = await prepare();
  act(() => result.current.setKg('1,5'));
  await act(async () => {await result.current.save();});
  expect(mockEnqueue).toHaveBeenLastCalledWith('nutrition.deliver', expect.objectContaining({cantidad_kg: 1.5,
    lote_id: 'lot', potrero_id: 'paddock', racion_id: 'recipe', formula_version: 7, fecha: expect.any(Number)}), expect.any(String));
  expect(Alert.alert).toHaveBeenCalledWith('Entrega capturada', expect.stringContaining('Pendiente de confirmación'));
  expect(close).toHaveBeenCalledTimes(1);
});
it('keeps the form open on invalid input or technical capture failure', async () => {
  mockEnqueue.mockReset(); const {result, close} = await prepare();
  act(() => result.current.setKg('1,5xx'));
  await act(async () => {await result.current.save();});
  expect(mockEnqueue).not.toHaveBeenCalled(); expect(result.current.error).toContain('kg totales positivos');
  mockEnqueue.mockRejectedValue(new Error('SQL secret database'));
  act(() => result.current.setKg('2'));
  await act(async () => {await result.current.save();});
  expect(result.current.error).toContain('delivery-reference'); expect(result.current.error).not.toContain('SQL');
  expect(close).not.toHaveBeenCalled();
});

it('retains a stable key/date after a failed capture and blocks two submissions in the same render', async () => {
  mockEnqueue.mockReset().mockRejectedValueOnce(new Error('storage failure')).mockResolvedValue('key');
  const {result, close} = await prepare();
  act(() => result.current.setKg('2'));
  await act(async () => {await Promise.all([result.current.save(), result.current.save()]);});
  expect(mockEnqueue).toHaveBeenCalledTimes(1);
  expect(close).not.toHaveBeenCalled();
  await act(() => result.current.save());
  expect(mockEnqueue.mock.calls[1]).toEqual(mockEnqueue.mock.calls[0]);
  expect(close).toHaveBeenCalledTimes(1);
});
