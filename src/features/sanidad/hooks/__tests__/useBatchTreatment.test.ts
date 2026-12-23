import {act, renderHook, waitFor} from '@testing-library/react-native';
import {Alert} from 'react-native';
import {useServerState} from '@store/serverStateStore';
const mockEnqueue = jest.fn();
jest.mock('@store/commandQueueStore', () => ({useCommandQueue: {getState: () => ({enqueue: mockEnqueue})}}));
jest.mock('../useTreatmentCatalog', () => ({useTreatmentCatalog: () => ({loading:false,error:null,operations:[{id:'op',nombre:'Producto',diasCarencia:10}]})}));
import {useBatchTreatment} from '../useBatchTreatment';
import {completeTreatmentCapture} from '@features/scan/model/completeTreatmentCapture';
beforeEach(() => {
 mockEnqueue.mockReset().mockResolvedValue('key');
 useServerState.setState({deviceId:'device',role:'campo',asOf:Date.now(),
  healthSupplies:[{id:'s',operationId:'op',unit:'ml'}],
  batches:[{id:'b',supplyId:'s',name:'Partida',quantity:10,expiresAt:Date.now()+86400000}]});
});
it('checks total batch consumption while keeping dose per animal in the command', async () => {
 const captured=jest.fn();
 const {result}=renderHook(() => useBatchTreatment(['a','b'],captured));
 act(() => {result.current.selectOperation('op');result.current.setBatchId('b');result.current.setDose('6');});
 expect(result.current.total).toBe(12);expect(result.current.valid).toBe(false);
 expect(result.current.error).toContain('consumo total');
 act(() => result.current.setDose('2,5'));
 expect(result.current.total).toBe(5);
 await act(() => result.current.save());
 expect(mockEnqueue).toHaveBeenCalledWith('health.apply-many',expect.objectContaining({animal_ids:['a','b'],dosis:2.5}),expect.any(String));
 expect(captured).toHaveBeenCalledWith(['a','b']);
});
it('retains identity/date on storage failure and prevents double confirmation', async () => {
 const alert=jest.spyOn(Alert,'alert').mockImplementation(() => undefined);
 mockEnqueue.mockRejectedValueOnce(new Error('storage'));
 const captured=jest.fn();
 const {result}=renderHook(() => useBatchTreatment(['a','b'],captured));
 act(() => {result.current.selectOperation('op');result.current.setBatchId('b');result.current.setDose('2');});
 await act(async () => {await Promise.all([result.current.save(),result.current.save()]);});
 expect(mockEnqueue).toHaveBeenCalledTimes(1);expect(captured).not.toHaveBeenCalled();
 await act(() => result.current.save());
 expect(mockEnqueue.mock.calls[1]).toEqual(mockEnqueue.mock.calls[0]);
 expect(captured).toHaveBeenCalledTimes(1);
 alert.mockRestore();
});
it('does not mark recipients added later as captured, and rejects duplicate selections', async () => {
 const {result}=renderHook(() => useBatchTreatment(['a','a'],jest.fn()));
 await waitFor(() => expect(result.current.valid).toBe(false));
 expect(result.current.error).toContain('sin repetir');
 const rows=completeTreatmentCapture([
  {rfid:'A',animalId:'a',status:'pending',scannedAt:1},
  {rfid:'B',animalId:'b',status:'pending',scannedAt:2},
  {rfid:'UNKNOWN',status:'pending_registration',scannedAt:3},
 ],['a']);
 expect(rows.map(row=>row.status)).toEqual(['processed','pending','pending_registration']);
});
