import type {Database} from '@nozbe/watermelondb';
import {synchronize} from '@nozbe/watermelondb/sync';
import {useCommandQueue} from '@store/commandQueueStore';
import {sendPendingCommands} from '../commands';
import {synchronizeDevice} from '../synchronizeDevice';
jest.mock('@nozbe/watermelondb/sync',()=>({synchronize:jest.fn()}));
jest.mock('../commands',()=>({sendPendingCommands:jest.fn()}));
const database={adapter:{getLocal:jest.fn<Promise<string|null>,[string]>(async()=>null),setLocal:jest.fn(async()=>undefined)}} as unknown as Database;
beforeEach(()=>{jest.clearAllMocks();useCommandQueue.setState({commands:[]});});
it('publishes a newly created animal before its queued treatment and refreshes the receipt',async()=>{
 const order:string[]=[];
 jest.mocked(synchronize).mockImplementation(async()=>{order.push('identities');});
 jest.mocked(sendPendingCommands).mockImplementation(async()=>{order.push('treatment');});
 useCommandQueue.setState({commands:[{key:'one',name:'health.apply',data:{},deviceId:'device',status:'pending',message:null,receipt:null}]});
 await synchronizeDevice(database,'https://device.invalid',()=>true);
 expect(order).toEqual(['identities','treatment','identities']);
});
it('leaves dependent commands pending when the animal push fails',async()=>{
 jest.mocked(synchronize).mockRejectedValueOnce(new Error('conflict'));
 await expect(synchronizeDevice(database,'https://device.invalid',()=>true)).rejects.toThrow('conflict');
 expect(sendPendingCommands).not.toHaveBeenCalled();
});
it('does not send a command after the operator changes during synchronization',async()=>{
 let current=true;
 jest.mocked(synchronize).mockImplementationOnce(async()=>{current=false;});
 await expect(synchronizeDevice(database,'https://device.invalid',()=>current)).rejects.toThrow('authorization changed');
 expect(sendPendingCommands).not.toHaveBeenCalled();
});

it('requests a full pull after repairing an old recipe layout before marking the repair confirmed', async () => {
 const migrated = {adapter: {getLocal: jest.fn(async () => 'pending'), setLocal: jest.fn(async () => undefined)}} as unknown as Database;
 const request = jest.spyOn(global, 'fetch').mockResolvedValue({ok: true, json: async () => ({timestamp: 1000, changes: {}})} as Response);
 jest.mocked(synchronize).mockImplementationOnce(async options => {
  await options.pullChanges({lastPulledAt: 500, schemaVersion: 4, migration: null});
 });
 await synchronizeDevice(migrated, 'https://device.invalid', () => true);
 expect(String(request.mock.calls[0][0])).toContain('last_pulled_at=0');
 expect(migrated.adapter.setLocal).toHaveBeenCalledWith('ganpro-recipes-v4-pull', 'done');
 request.mockRestore();
});
