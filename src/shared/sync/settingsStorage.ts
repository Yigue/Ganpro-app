import AsyncStorage from '@react-native-async-storage/async-storage';
import * as SecureStore from 'expo-secure-store';
import {z} from 'zod';
import type {StateStorage} from 'zustand/middleware';
const settings=z.object({state:z.object({syncApiUrl:z.string().optional()}).passthrough(),version:z.number().optional()});
const credentialKey='ganpro-sync-url';
/** Migrate the device credential into platform-protected storage while retaining ordinary preferences. */
export const settingsStorage:StateStorage={
 async getItem(name){
  const raw=await AsyncStorage.getItem(name);
  const stored=settings.parse(raw?JSON.parse(raw):{state:{},version:0});
  const previous=stored.state.syncApiUrl;
  const secret=await SecureStore.getItemAsync(credentialKey);
  if(previous&&!secret)await SecureStore.setItemAsync(credentialKey,previous);
  if(previous){
   const publicState={...stored.state};delete publicState.syncApiUrl;
   await AsyncStorage.setItem(name,JSON.stringify({...stored,state:publicState}));
  }
  return JSON.stringify({...stored,state:{...stored.state,syncApiUrl:secret??previous??''}});
 },
 async setItem(name,value){
  const stored=settings.parse(JSON.parse(value));
  const publicState={...stored.state};delete publicState.syncApiUrl;
  await AsyncStorage.setItem(name,JSON.stringify({...stored,state:publicState}));
 },
 async removeItem(name){
  await SecureStore.deleteItemAsync(credentialKey);await AsyncStorage.removeItem(name);
 },
};
export const saveDeviceUrl=(url:string)=>url?SecureStore.setItemAsync(credentialKey,url):SecureStore.deleteItemAsync(credentialKey);
