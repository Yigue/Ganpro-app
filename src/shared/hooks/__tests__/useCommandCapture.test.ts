import {act, renderHook} from '@testing-library/react-native';
import {Alert} from 'react-native';
import {useCommandCapture, type CommandCapture} from '../useCommandCapture';
it('uses one capture across retries and a different identity only for a new form session', async () => {
 const alert=jest.spyOn(Alert,'alert').mockImplementation(() => undefined);
 const task=jest.fn<Promise<void>,[CommandCapture]>().mockRejectedValueOnce(new Error('private provider payload')).mockResolvedValue(undefined);
 const hook=renderHook(({visible}: {visible: boolean})=>useCommandCapture(visible),{initialProps:{visible:true}});
 await act(async () => {await hook.result.current(task);});
 await act(async () => {await hook.result.current(task);});
 expect(task.mock.calls[0][0]).toEqual(task.mock.calls[1][0]);
 expect(alert.mock.calls[0][1]).toContain('Referencia:');
 expect(alert.mock.calls[0][1]).not.toContain('private provider');
 hook.rerender({visible:false});hook.rerender({visible:true});
 await act(async () => {await hook.result.current(task);});
 expect(task.mock.calls[2][0].key).not.toBe(task.mock.calls[1][0].key);
 alert.mockRestore();
});
