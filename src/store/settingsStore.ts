import { create } from 'zustand';
import { persist, createJSONStorage } from 'zustand/middleware';
import {settingsStorage,saveDeviceUrl} from '@shared/sync/settingsStorage';
import {useServerState} from './serverStateStore';

interface SettingsState {
  _hydrated: boolean;
  syncApiUrl: string;
  hapticEnabled: boolean;
  soundEnabled: boolean;
  autoFocusRFID: boolean;

  setHydrated: (v: boolean) => void;
  setSyncApiUrl: (url: string) => Promise<void>;
  setHapticEnabled: (enabled: boolean) => void;
  setSoundEnabled: (enabled: boolean) => void;
  setAutoFocusRFID: (enabled: boolean) => void;
}

export const useSettingsStore = create<SettingsState>()(
  persist(
    (set) => ({
      _hydrated: false,
      syncApiUrl: '',
      hapticEnabled: true,
      soundEnabled: true,
      autoFocusRFID: true,

      setHydrated: (v) => set({ _hydrated: v }),
      setSyncApiUrl: async (syncApiUrl) => {
        await saveDeviceUrl(syncApiUrl);
        useServerState.setState({deviceId:null,role:null,asOf:null,cash:null,withdrawals:[],healthSupplies:[],batches:[]});
        set({syncApiUrl});
      },
      setHapticEnabled: (hapticEnabled) => set({ hapticEnabled }),
      setSoundEnabled: (soundEnabled) => set({ soundEnabled }),
      setAutoFocusRFID: (autoFocusRFID) => set({ autoFocusRFID }),
    }),
    {
      name: 'ganpro-settings',
      storage: createJSONStorage(() => settingsStorage),
      onRehydrateStorage: () => (state,error) => {
        if(error){useSettingsStore.setState({_hydrated:true});return;}
        state?.setHydrated(true);
      },
    }
  )
);
