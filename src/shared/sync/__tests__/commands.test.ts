import AsyncStorage from '@react-native-async-storage/async-storage';
import {useCommandQueue} from '@store/commandQueueStore';
import {useServerState} from '@store/serverStateStore';
import {sendPendingCommands} from '../commands';
beforeEach(async()=>{
 await useCommandQueue.persist.rehydrate();
 useCommandQueue.setState({commands:[]});
 useServerState.setState({deviceId:'30000000-0000-4000-8000-000000000001'});
});
it('persists an operation before acknowledging capture and replays its key after a lost response',async()=>{
 const key=await useCommandQueue.getState().enqueue('finance.document',{monto:'12.50',tipo:'GASTO'});
 expect(AsyncStorage.setItem).toHaveBeenCalledWith('ganpro-command-queue',expect.stringContaining(key));
 const request=jest.spyOn(global,'fetch').mockRejectedValueOnce(new Error('lost')).mockResolvedValueOnce({
  ok:true,json:async()=>({id:'receipt'}),
 } as Response);
 await expect(sendPendingCommands('https://field.invalid/api/k/token')).rejects.toThrow('lost');
 expect(useCommandQueue.getState().commands[0].status).toBe('pending');
 await sendPendingCommands('https://field.invalid/api/k/token');
 expect(useCommandQueue.getState().commands[0]).toMatchObject({key,status:'confirmed',receipt:{id:'receipt'}});
 expect(JSON.parse(String(request.mock.calls[0][1]?.body)).key).toBe(key);
 expect(JSON.parse(String(request.mock.calls[1][1]?.body)).key).toBe(key);
 request.mockRestore();
});
it('keeps a rejected physical capture for review',async()=>{
 await useCommandQueue.getState().enqueue('health.apply',{animal_id:'a',dosis:5});
 const request=jest.spyOn(global,'fetch').mockResolvedValue({ok:false,status:409,json:async()=>({code:'CONFLICT',requestId:'ref'})} as Response);
 await sendPendingCommands('https://field.invalid/api/k/token');
 expect(useCommandQueue.getState().commands[0]).toMatchObject({status:'review'});
 request.mockRestore();
});

it('retains a command when a successful HTTP response lacks a valid receipt',async()=>{
 await useCommandQueue.getState().enqueue('finance.document',{monto:'12.50',tipo:'GASTO'});
 const request=jest.spyOn(global,'fetch').mockResolvedValue({ok:true,json:async()=>({})} as Response);
 await expect(sendPendingCommands('https://field.invalid/api/k/token')).rejects.toThrow('confirmación');
 expect(useCommandQueue.getState().commands[0].status).toBe('pending');
 request.mockRestore();
});

it('retains one nutrition delivery key and its total kg across a lost confirmation', async () => {
 const key = await useCommandQueue.getState().enqueue('nutrition.deliver', {lote_id:'lot',potrero_id:'paddock',racion_id:'recipe',cantidad_kg:1.5,fecha:1000,notas:''});
 const request = jest.spyOn(global,'fetch').mockRejectedValueOnce(new Error('lost')).mockResolvedValueOnce({ok:true,json:async()=>({id:'delivery'})} as Response);
 await expect(sendPendingCommands('https://device.invalid')).rejects.toThrow('lost');
 await sendPendingCommands('https://device.invalid');
 expect(useCommandQueue.getState().commands[0]).toMatchObject({key,name:'nutrition.deliver',status:'confirmed',data:{cantidad_kg:1.5}});
 expect(JSON.parse(String(request.mock.calls[0][1]?.body)).key).toBe(key);
 expect(JSON.parse(String(request.mock.calls[1][1]?.body)).key).toBe(key);
 request.mockRestore();
});

it('keeps one stable capture across storage failure, concurrent retry, confirmation and reordered fields', async () => {
 const key = '30000000-0000-4000-8000-000000000099';
 const data = {animal_id: 'a', dosis: 2.5, fecha: 1800000000000};
 jest.mocked(AsyncStorage.setItem).mockRejectedValueOnce(new Error('disk unavailable'));
 await expect(useCommandQueue.getState().enqueue('health.apply', data, key)).rejects.toThrow('disk unavailable');
 expect(useCommandQueue.getState().commands).toHaveLength(0);
 await Promise.all([useCommandQueue.getState().enqueue('health.apply', data, key),
  useCommandQueue.getState().enqueue('health.apply', {fecha: data.fecha, dosis: 2.5, animal_id: 'a'}, key)]);
 expect(useCommandQueue.getState().commands).toHaveLength(1);
 useCommandQueue.getState().resolve(key, 'confirmed', null, {id: 'receipt'});
 await useCommandQueue.getState().enqueue('health.apply', data, key);
 expect(useCommandQueue.getState().commands).toHaveLength(1);
 expect(useCommandQueue.getState().commands[0].status).toBe('confirmed');
 await expect(useCommandQueue.getState().enqueue('health.apply', {...data, dosis: 3}, key)).rejects.toThrow('otros datos');
 expect(useCommandQueue.getState().commands[0].data).toEqual(data);
});
