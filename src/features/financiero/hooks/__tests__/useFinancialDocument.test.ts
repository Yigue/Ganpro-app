import {act, renderHook} from '@testing-library/react-native';
import {Alert} from 'react-native';
import {useServerState} from '@store/serverStateStore';
const mockEnqueue = jest.fn();
jest.mock('@store/commandQueueStore', () => ({useCommandQueue: {getState: () => ({enqueue: mockEnqueue})}}));
import {useFinancialDocument} from '../useFinancialDocument';
import {documentAmount} from '../../model/documentInput';
beforeEach(() => {
 mockEnqueue.mockReset().mockResolvedValue('key');
 useServerState.setState({deviceId:'device', role:'campo'});
});
it.each([['12,50','12.50'],['0001.2','1.20'],['0,01','0.01'],['2.675',null],['0',null],['1e3',null],['1.000,50',null]])('preserves declared cents: %s -> %s', (input, expected) => {
 expect(documentAmount(input)).toBe(expected);
});
it('validates input and captures one document, with equal key/date after failure and no implicit cash', async () => {
 const alert = jest.spyOn(Alert,'alert').mockImplementation(() => undefined);
 mockEnqueue.mockRejectedValueOnce(new Error('private SQL'));
 const close = jest.fn();
 const {result} = renderHook(() => useFinancialDocument(true,close));
 expect(result.current.canSave).toBe(false);
 act(() => {result.current.setMonto('12,50');result.current.setCounterparty('Proveedor');});
 await act(async () => {await Promise.all([result.current.handleSave(),result.current.handleSave()]);});
 expect(mockEnqueue).toHaveBeenCalledTimes(1);
 expect(close).not.toHaveBeenCalled();
 expect(alert.mock.calls[0][1]).not.toContain('private SQL');
 await act(() => result.current.handleSave());
 expect(mockEnqueue.mock.calls[1]).toEqual(mockEnqueue.mock.calls[0]);
 expect(mockEnqueue.mock.calls[1][1]).toMatchObject({monto:'12.50',tipo:'GASTO',contraparte:'Proveedor'});
 expect(mockEnqueue.mock.calls[1][1].pagado).toBeUndefined();
 expect(mockEnqueue.mock.calls[1][1].cuenta_id).toBeUndefined();
 expect(close).toHaveBeenCalledTimes(1);
 alert.mockRestore();
});
it('requires an authorized device and rejects livestock operations through an unlinked document', async () => {
 const {result} = renderHook(() => useFinancialDocument(true,jest.fn()));
 act(() => {result.current.setMonto('100');result.current.setCounterparty('Cliente');result.current.setCategoria('VENTA');});
 expect(result.current.canSave).toBe(false);
 act(() => {result.current.setCategoria('OTRO');useServerState.setState({deviceId:null});});
 await act(() => result.current.handleSave());
 expect(mockEnqueue).not.toHaveBeenCalled();
});
