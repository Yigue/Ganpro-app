import {recordNativeFailure} from '@shared/utils/nativeFailure';
import { useCallback, useEffect, useRef } from 'react';
import { Audio } from 'expo-av';
import { useSettingsStore } from '@store/settingsStore';

interface SoundFeedback {
  playSuccess: () => Promise<void>;
  playError: () => Promise<void>;
}

export function useSoundFeedback(): SoundFeedback {
  const soundEnabled = useSettingsStore((s) => s.soundEnabled);
  const successSoundRef = useRef<Audio.Sound | null>(null);
  const errorSoundRef = useRef<Audio.Sound | null>(null);

  useEffect(() => {
    let mounted = true;

    async function loadSounds() {
      await Audio.setAudioModeAsync({
        playsInSilentModeIOS: true, // Play even on iOS silent switch
        allowsRecordingIOS: false,
        staysActiveInBackground: false,
      });

      const { sound: successSound } = await Audio.Sound.createAsync(
        // eslint-disable-next-line @typescript-eslint/no-var-requires
        require('../../../assets/sounds/scan_success.mp3') as number,
        { shouldPlay: false, volume: 0.8 }
      );
      const { sound: errorSound } = await Audio.Sound.createAsync(
        // eslint-disable-next-line @typescript-eslint/no-var-requires
        require('../../../assets/sounds/scan_error.mp3') as number,
        { shouldPlay: false, volume: 0.8 }
      );

      if (mounted) {
        successSoundRef.current = successSound;
        errorSoundRef.current = errorSound;
      }
    }

    loadSounds().catch((error: unknown) => {recordNativeFailure(error, 'feedback.sound-load');});

    return () => {
      mounted = false;
      void successSoundRef.current?.unloadAsync().catch((error: unknown) => {recordNativeFailure(error, 'feedback.sound-unload');});
      void errorSoundRef.current?.unloadAsync().catch((error: unknown) => {recordNativeFailure(error, 'feedback.sound-unload');});
    };
  }, []);

  const playSuccess = useCallback(async () => {
    if (!soundEnabled || !successSoundRef.current) return;
    try {
      await successSoundRef.current.replayAsync();
    } catch (error) {
      recordNativeFailure(error, 'feedback.sound-play');
    }
  }, [soundEnabled]);

  const playError = useCallback(async () => {
    if (!soundEnabled || !errorSoundRef.current) return;
    try {
      await errorSoundRef.current.replayAsync();
    } catch (error) {
      recordNativeFailure(error, 'feedback.sound-play');
    }
  }, [soundEnabled]);

  return { playSuccess, playError };
}
