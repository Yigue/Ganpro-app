import {restoreRecipeCache} from './restoreRecipeCache';
import React, {useEffect, useState} from 'react';
import {ActivityIndicator, Text, View} from 'react-native';
import {useDatabase} from '@shared/hooks/useDatabase';
import {recordNativeFailure} from '@shared/utils/nativeFailure';
import {shareRecoveryCapture} from '@shared/sync/recoveryCapture';
import {Button} from '@shared/components/Button';
import {colors, spacing} from '@theme/index';
interface Props {children: React.ReactNode}
type Readiness = {status: 'loading'} | {status: 'ready'} | {status: 'failed'; reference: string};

/** Check the local adapter before enabling capture or sync. Retrying only reads; it never resets data. */
export function DatabaseReadyGate({children}: Props) {
  const database = useDatabase();
  const [attempt, setAttempt] = useState(0);
  const [readiness, setReadiness] = useState<Readiness>({status: 'loading'});
  useEffect(() => {
    let current = true;
    const fail = (error: unknown) => {
      if (!current) return;
      current = false;
      setReadiness({status: 'failed', reference: recordNativeFailure(error, 'database.startup')});
    };
    setReadiness({status: 'loading'});
    const timer = setTimeout(() => fail(new Error('LocalDatabaseTimeout')), 20000);
    // Promise.resolve also captures a synchronous query/bridge exception.
    void Promise.resolve().then(() => restoreRecipeCache(database)).then(() => database.get('animals').query().fetchCount()).then(() => {
      if (current) setReadiness({status: 'ready'});
      clearTimeout(timer);
    }).catch(error => { clearTimeout(timer); fail(error); });
    return () => { current = false; clearTimeout(timer); };
  }, [database, attempt]);
  if (readiness.status === 'ready') return <>{children}</>;
  return <View style={{flex: 1, justifyContent: 'center', padding: spacing.xl, gap: spacing.md, backgroundColor: colors.background}}>
    {readiness.status === 'loading' ? <>
      <ActivityIndicator color={colors.primary}/>
      <Text style={{color: colors.textPrimary}}>Abriendo el inventario local…</Text>
    </> : <>
      <Text style={{color: colors.textPrimary}}>No se pudo abrir el inventario local.</Text>
      <Text style={{color: colors.textSecondary}}>Reintentá. Si continúa, cerrá y abrí Ganpro y compartí esta referencia con soporte. No desinstales la app ni borres sus datos: podría haber capturas pendientes.</Text>
      <Text style={{color: colors.textSecondary}}>Referencia: {readiness.reference}</Text>
      <Button label="COMPARTIR CAPTURAS PARA REVISIÓN" onPress={() => {void shareRecoveryCapture();}}/>
      <Button label="REINTENTAR APERTURA" onPress={() => setAttempt(value => value + 1)}/>
    </>}
  </View>;
}
