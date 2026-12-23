import {act, renderHook, waitFor} from '@testing-library/react-native';
import {Alert} from 'react-native';
import {useServerState} from '@store/serverStateStore';
import {useCommandQueue} from '@store/commandQueueStore';
const mockFind = jest.fn();
const mockCatalog = jest.fn();
const mockDatabase = {};
jest.mock('@shared/hooks/useDatabase', () => ({useDatabase: () => mockDatabase}));
jest.mock('@data/repositories/AnimalRepository', () => ({AnimalRepository: jest.fn(() => ({findByRfid: mockFind}))}));
jest.mock('@data/repositories/SanidadRepository', () => ({SanidadRepository: jest.fn(() => ({queryOperations: () => ({fetch: mockCatalog})}))}));
import {useTreatmentForm} from '../useTreatmentForm';
const animal = {id: 'a', idCaravana: 'A', sexo: 'H', categoria: 'Vaca', estado: 'ACTIVO'};
const mockEnqueue = jest.fn();
beforeEach(() => {
 jest.clearAllMocks();
 mockFind.mockResolvedValue(animal);
 mockCatalog.mockResolvedValue([{id: 'op', nombre: 'Vacuna', diasCarencia: 5}]);
 mockEnqueue.mockResolvedValue('key');
 useCommandQueue.setState({enqueue: mockEnqueue});
 useServerState.setState({deviceId: 'authorized-device', role: 'campo', asOf: Date.now(),
  healthSupplies: [{id: 'supply', operationId: 'op', unit: 'ml'}],
  batches: [{id: 'batch', supplyId: 'supply', name: 'Partida', quantity: 10, expiresAt: Date.now() + 86400000}]});
});
async function ready(close = jest.fn()) {
 const hook = renderHook(() => useTreatmentForm({visible: true, initialRfid: 'A', onClose: close}));
 await waitFor(() => expect(hook.result.current.lookup.animal?.id).toBe('a'));
 await waitFor(() => expect(hook.result.current.catalog.loading).toBe(false));
 return hook;
}
it('requires explicit medicine dose, rejects stock overflow and sends decimal comma in the supply unit', async () => {
 const {result} = await ready();
 act(() => {result.current.selectOperation('op'); result.current.setBatchId('batch');});
 expect(result.current.canSave).toBe(false);
 expect(result.current.doseError).toContain('ml');
 act(() => result.current.setDosis('11'));
 expect(result.current.canSave).toBe(false);
 expect(result.current.doseError).toContain('stock');
 act(() => result.current.setDosis('2,5'));
 expect(result.current.canSave).toBe(true);
 await act(() => result.current.save());
 expect(mockEnqueue).toHaveBeenCalledWith('health.apply', expect.objectContaining({animal_id: 'a', dosis: 2.5, insumo_id: 'supply', partida_id: 'batch'}), expect.any(String));
});
it('preserves an unknown optional dose as null for a procedure without a medicine', async () => {
 useServerState.setState({healthSupplies: [], batches: []});
 const {result} = await ready();
 act(() => result.current.selectOperation('op'));
 await act(() => result.current.save());
 expect(mockEnqueue.mock.calls[0][1]).toMatchObject({dosis: null, insumo_id: null, partida_id: null});
});
it('ignores a late lookup after editing the RFID, and after a newer lookup succeeded', async () => {
 let finishOld: (value: typeof animal) => void = () => undefined;
 const old = new Promise<typeof animal>(resolve => {finishOld = resolve;});
 const {result} = await ready();
 mockFind.mockReturnValueOnce(old).mockResolvedValueOnce({...animal, id: 'b', idCaravana: 'B'});
 act(() => {result.current.lookup.setRfid('old'); void result.current.lookup.lookup('old');});
 act(() => {result.current.lookup.setRfid('B'); void result.current.lookup.lookup('B');});
 await waitFor(() => expect(result.current.lookup.animal?.id).toBe('b'));
 await act(async () => {finishOld(animal); await old;});
 expect(result.current.lookup.animal?.id).toBe('b');
 expect(result.current.lookup.rfid).toBe('B');
});
it('retains capture key and effective date on failure, prevents double confirmation and hides database details', async () => {
 const alert = jest.spyOn(Alert, 'alert').mockImplementation(() => undefined);
 const close = jest.fn();
 mockEnqueue.mockRejectedValueOnce(new Error('private SQL or credential'));
 const {result} = await ready(close);
 act(() => {result.current.selectOperation('op'); result.current.setBatchId('batch'); result.current.setDosis('2');});
 await act(async () => {await Promise.all([result.current.save(), result.current.save()]);});
 expect(mockEnqueue).toHaveBeenCalledTimes(1);
 expect(close).not.toHaveBeenCalled();
 expect(alert.mock.calls[0][1]).toContain('Referencia:');
 expect(alert.mock.calls[0][1]).not.toContain('private SQL');
 await act(() => result.current.save());
 expect(mockEnqueue.mock.calls[1]).toEqual(mockEnqueue.mock.calls[0]);
 expect(close).toHaveBeenCalledTimes(1);
 alert.mockRestore();
});
it('refuses expired medicine or an unauthorized device', async () => {
 useServerState.setState({batches: [{id: 'batch', supplyId: 'supply', name: 'Expired', quantity: 10, expiresAt: Date.now() - 1000}]});
 const {result} = await ready();
 act(() => {result.current.selectOperation('op'); result.current.setBatchId('batch'); result.current.setDosis('2');});
 expect(result.current.canSave).toBe(false);
 act(() => useServerState.setState({deviceId: null, role: null}));
 expect(result.current.authorized).toBe(false);
 await act(() => result.current.save());
 expect(mockEnqueue).not.toHaveBeenCalled();
});
it('does not treat a failed catalog read as permission to capture an operation', async () => {
 mockCatalog.mockRejectedValue(new Error('private SQL or credential'));
 const {result} = await ready();
 expect(result.current.catalog.error).toContain('Referencia:');
 expect(result.current.catalog.error).not.toContain('private SQL');
 act(() => result.current.selectOperation('op'));
 expect(result.current.canSave).toBe(false);
});
