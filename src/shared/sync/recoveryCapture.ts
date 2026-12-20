import AsyncStorage from '@react-native-async-storage/async-storage';
import {Alert, Share} from 'react-native';
import {useCommandQueue} from '@store/commandQueueStore';
import {useScanStore} from '@store/scanStore';
import {recordNativeFailure} from '@shared/utils/nativeFailure';
/** Recovery does not require SQLite or a server connection, and never removes captured data. */
export async function shareRecoveryCapture(): Promise<void> {
  try {
    const storedSession = await AsyncStorage.getItem('ganpro-scan-session');
    const legacyRations = await AsyncStorage.getItem('ganpro-recovery-raciones-v3');
    const capture = {
      legacyRations,
      version: 1,
      commands: useCommandQueue.getState().commands.filter(command => command.status !== 'confirmed'),
      readings: useScanStore.getState().queue,
      storedSession,
    };
    await Share.share({title: 'Capturas de Ganpro', message: JSON.stringify(capture, null, 2)});
  } catch (error) {
    const reference = recordNativeFailure(error, 'capture.export');
    Alert.alert('Copia de capturas', `No se pudo preparar la copia. Conservá los datos y reintentá. Referencia: ${reference}`);
  }
}
