import React, {useEffect, useState} from 'react';
import {Text} from 'react-native';
import AsyncStorage from '@react-native-async-storage/async-storage';
import {z} from 'zod';
import {colors} from '@theme/index';
import {recordNativeFailure} from '@shared/utils/nativeFailure';
const previous = z.array(z.object({nombre: z.string().optional(), _status: z.string().optional()}).passthrough());
export function LegacyNutritionNotice() {
  const [count, setCount] = useState(0);
  useEffect(() => {
    let current = true;
    void AsyncStorage.getItem('ganpro-recovery-raciones-v3').then(raw => {
      if (!raw) return;
      const rows = previous.parse(JSON.parse(raw));
      if (current) setCount(rows.filter(row => row.nombre === undefined || row._status !== 'synced').length);
    }).catch((error: unknown) => {recordNativeFailure(error, 'nutrition.legacy-notice');});
    return () => {current = false;};
  }, []);
  return count ? <Text accessibilityRole="alert" style={{color: colors.warning}}>
    {count} registros anteriores de nutrición requieren revisión. Se conserva su copia completa en «Compartir capturas para revisión». Los planes anteriores no se convierten automáticamente en entregas ni consumos.
  </Text> : null;
}
