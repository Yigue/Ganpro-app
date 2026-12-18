import AsyncStorage from '@react-native-async-storage/async-storage';
import * as SecureStore from 'expo-secure-store';
import {settingsStorage} from '../settingsStorage';
beforeEach(()=>jest.clearAllMocks());
it('moves a legacy credential before removing plaintext and preserves preferences',async()=>{
 jest.mocked(AsyncStorage.getItem).mockResolvedValueOnce(JSON.stringify({state:{syncApiUrl:'https://device.invalid/secret',sonido:true},version:0}));
 const restored=JSON.parse((await settingsStorage.getItem('settings'))!);
 expect(SecureStore.setItemAsync).toHaveBeenCalledWith('ganpro-sync-url','https://device.invalid/secret');
 expect(JSON.parse(jest.mocked(AsyncStorage.setItem).mock.calls[0][1])).toEqual({state:{sonido:true},version:0});
 expect(restored.state).toEqual({syncApiUrl:'https://device.invalid/secret',sonido:true});
});
it('retains the old credential when secure migration fails',async()=>{
 jest.mocked(AsyncStorage.getItem).mockResolvedValueOnce(JSON.stringify({state:{syncApiUrl:'https://device.invalid/secret'}}));
 jest.mocked(SecureStore.setItemAsync).mockRejectedValueOnce(new Error('locked'));
 await expect(settingsStorage.getItem('settings')).rejects.toThrow('locked');
 expect(AsyncStorage.setItem).not.toHaveBeenCalled();
});
