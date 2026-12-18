import {synchronizeDevice} from '@shared/sync/synchronizeDevice';
import {recordNativeFailure} from '@shared/utils/nativeFailure';
import {useCommandQueue} from '@store/commandQueueStore';
import { useEffect, useRef, useCallback } from 'react';
import type { NetInfoState } from '@react-native-community/netinfo';
import NetInfo from '@react-native-community/netinfo';
import { useDatabase } from './useDatabase';
import { useSyncStore } from '@store/syncStore';
import { useSettingsStore } from '@store/settingsStore';

const SYNC_DEBOUNCE_MS = 5_000; // Prevent sync storms: min 5s between syncs
const BACKOFF_SCHEDULE_MS = [5_000, 15_000, 30_000, 60_000, 300_000] as const;

export function useSyncronization(): void {
  const database = useDatabase();
  const requested = useSyncStore(state => state.requested);
  const setStatus = useSyncStore(s => s.setStatus);
  const setOnline = useSyncStore(s => s.setOnline);
  const setSyncSuccess = useSyncStore(s => s.setSyncSuccess);
  const setSyncError = useSyncStore(s => s.setSyncError);
  const syncApiUrl = useSettingsStore((s) => s.syncApiUrl);

  const activeRef = useRef(false);
  const generationRef = useRef(0);
  const runningRef = useRef(false);
  const dirtyRef = useRef(false);
  const lastSyncAttemptRef = useRef<number>(0);
  const retryTimeoutRef = useRef<ReturnType<typeof setTimeout> | null>(null);
  const retryCountRef = useRef<number>(0);

  const runSync = useCallback(async () => {
    if (!activeRef.current || !syncApiUrl || !useSyncStore.getState().isOnline) return; // No backend configured → offline mode

    if (runningRef.current) { dirtyRef.current = true; return; }
    const now = Date.now();
    if (now - lastSyncAttemptRef.current < SYNC_DEBOUNCE_MS) return;
    lastSyncAttemptRef.current = now;

    runningRef.current = true;
    dirtyRef.current = false;
    setStatus('syncing');

    try {
      const generation = generationRef.current;
      const isCurrent=()=>activeRef.current && generationRef.current===generation && useSettingsStore.getState().syncApiUrl===syncApiUrl;
      await synchronizeDevice(database,syncApiUrl,isCurrent);
      if(!isCurrent())return;

      retryCountRef.current = 0;
      if (retryTimeoutRef.current) {
        clearTimeout(retryTimeoutRef.current);
        retryTimeoutRef.current = null;
      }
      setSyncSuccess();
    } catch (error) {
      if(!activeRef.current || useSettingsStore.getState().syncApiUrl!==syncApiUrl)return;
      const delay =
        BACKOFF_SCHEDULE_MS[
          Math.min(retryCountRef.current, BACKOFF_SCHEDULE_MS.length - 1)
        ];
      const reference=recordNativeFailure(error,'device.synchronize');
      setSyncError('Hay registros pendientes de confirmar. Revisá la conexión o la autorización del dispositivo. Referencia '+reference);

      retryCountRef.current += 1;
      if (retryTimeoutRef.current) clearTimeout(retryTimeoutRef.current);
      retryTimeoutRef.current = setTimeout(() => { void runSync(); }, delay);
    } finally {
      runningRef.current = false;
      if (activeRef.current && dirtyRef.current) {
        if (retryTimeoutRef.current) clearTimeout(retryTimeoutRef.current);
        retryTimeoutRef.current = setTimeout(() => { useSyncStore.getState().requestSync(); }, SYNC_DEBOUNCE_MS);
      }
    }
  }, [database, syncApiUrl, setStatus, setSyncSuccess, setSyncError]);

  useEffect(() => {
    activeRef.current=true;
    generationRef.current+=1;
    return ()=>{activeRef.current=false;generationRef.current+=1;};
  },[syncApiUrl]);

  useEffect(() => { if (requested) void runSync(); }, [requested, runSync]);

  useEffect(() => {
    let previouslyOnline = false;

    const handleOnlineRecovery = () => {
      retryCountRef.current = 0;
      if (retryTimeoutRef.current) {
        clearTimeout(retryTimeoutRef.current);
        retryTimeoutRef.current = null;
      }
      lastSyncAttemptRef.current = 0;
      void runSync();
    };

    const commandChanges = useCommandQueue.subscribe((state, previous) => {
      if (state.commands.filter(command=>command.status==='pending').length <= previous.commands.filter(command=>command.status==='pending').length) return;
      if (retryTimeoutRef.current) clearTimeout(retryTimeoutRef.current);
      retryTimeoutRef.current = setTimeout(() => { void runSync(); }, SYNC_DEBOUNCE_MS);
    });
    const changes = database.withChangesForTables(['animals','eventos','animal_movements','operation_logs','movimientos_financieros']).subscribe(() => {
      if (runningRef.current) { dirtyRef.current = true; return; }
      setStatus('idle');
      if (retryTimeoutRef.current) clearTimeout(retryTimeoutRef.current);
      retryTimeoutRef.current = setTimeout(() => { void runSync(); }, SYNC_DEBOUNCE_MS);
    });
    const unsubscribe = NetInfo.addEventListener((state: NetInfoState) => {
      const isOnline = !!(state.isConnected && state.isInternetReachable);
      setOnline(isOnline);

      if (isOnline && !previouslyOnline) {
        handleOnlineRecovery();
      }
      previouslyOnline = isOnline;
    });

    void (async () => {
      const state = await NetInfo.fetch();
      if(!activeRef.current)return;
      const isOnline = !!(state.isConnected && state.isInternetReachable);
      setOnline(isOnline);
      previouslyOnline = isOnline;
      if (isOnline) void runSync();
    })();

    return () => {
      unsubscribe();
      changes.unsubscribe();
      commandChanges();
      if (retryTimeoutRef.current) clearTimeout(retryTimeoutRef.current);
    };
  }, [runSync, setOnline]);
}
