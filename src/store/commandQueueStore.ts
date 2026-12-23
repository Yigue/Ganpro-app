import {NativeValidationError} from '@shared/utils/nativeValidation';
import {create} from 'zustand';
import {persist,createJSONStorage} from 'zustand/middleware';
import AsyncStorage from '@react-native-async-storage/async-storage';
import {randomUUID} from 'expo-crypto';
import {useServerState} from './serverStateStore';

export interface PendingCommand {
  key:string;
  name:'finance.document'|'health.apply'|'health.apply-many'|'nutrition.deliver';
  deviceId:string;
  data:Record<string,string|number|boolean|null|string[]>;
  status:'pending'|'confirmed'|'review';
  message:string|null;
  receipt:unknown;
}
let enqueueTail: Promise<void> = Promise.resolve();
interface CommandQueue {
  commands:PendingCommand[];
  enqueue:(name:PendingCommand['name'],data:PendingCommand['data'],captureKey?:string)=>Promise<string>;
  resolve:(key:string,status:PendingCommand['status'],message:string|null,receipt?:unknown)=>void;
}
export const useCommandQueue=create<CommandQueue>()(persist((set)=>({
  commands:[],
  enqueue:async(name,data,captureKey)=>{
    if(!useCommandQueue.persist.hasHydrated())await useCommandQueue.persist.rehydrate();
    if(!useCommandQueue.persist.hasHydrated())throw new NativeValidationError('No se pudo recuperar la cola pendiente. Conservá los datos y revisá Ajustes.');
    const deviceId=useServerState.getState().deviceId;
    if(!deviceId)throw new NativeValidationError('Conectá el teléfono autorizado antes de preparar operaciones.');
    const key=captureKey??randomUUID();
    const write = enqueueTail.catch(() => undefined).then(async () => {
      const existing = useCommandQueue.getState().commands.find(command => command.key === key);
      if (existing) {
        const canonical = (value: PendingCommand['data']) => JSON.stringify(Object.keys(value).sort().map(field => [field,value[field]]));
        if (existing.name !== name || existing.deviceId !== deviceId || canonical(existing.data) !== canonical(data)) {
          throw new NativeValidationError('La captura ya tiene otros datos. Revisá la cola antes de registrar otra.');
        }
        return;
      }
      const commands: PendingCommand[] = [...useCommandQueue.getState().commands, {key,name,deviceId,data,status:'pending',message:null,receipt:null}];
      await AsyncStorage.setItem('ganpro-command-queue', JSON.stringify({state:{commands},version:0}));
      set({commands});
    });
    enqueueTail = write;
    await write;
    return key;
  },
  resolve:(key,status,message,receipt=null)=>set(state=>({
    commands:state.commands.map(command=>command.key===key?{...command,status,message,receipt}:command),
  })),
}),{name:'ganpro-command-queue',storage:createJSONStorage(()=>AsyncStorage)}));
