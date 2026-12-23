import {useEffect, useState} from 'react';
import {Alert} from 'react-native';
import {useServerState} from '@store/serverStateStore';
import {useCommandQueue} from '@store/commandQueueStore';
import {useCommandCapture} from '@shared/hooks/useCommandCapture';
import {parseDecimal} from '@shared/utils/numericInput';
import {nativeUserMessage} from '@shared/utils/nativeUserMessage';
import {useTreatmentCatalog} from './useTreatmentCatalog';
export function useBatchTreatment(ids: string[], onCaptured: (ids: string[]) => void) {
  const snapshot = useServerState();
  const catalog = useTreatmentCatalog(true);
  const selection = JSON.stringify([...ids].sort());
  const capture = useCommandCapture(selection);
  const [operationId, setOperationId] = useState('');
  const [batchId, setBatchId] = useState('');
  const [dose, setDose] = useState('');
  const [saving, setSaving] = useState(false);
  useEffect(() => {setOperationId(''); setBatchId(''); setDose('');}, [selection]);
  const supply = snapshot.healthSupplies.find(row => row.operationId === operationId);
  const batches = snapshot.batches.filter(row => row.supplyId === supply?.id);
  const batch = batches.find(row => row.id === batchId);
  const amount = parseDecimal(dose);
  const total = amount == null ? null : amount * ids.length;
  const authorized = snapshot.deviceId != null && snapshot.role != null;
  const error = catalog.error ?? (!authorized ? 'Autorizá el teléfono y sincronizá desde Ajustes.'
    : new Set(ids).size !== ids.length || ids.length < 1 || ids.length > 1000 ? 'Seleccioná de 1 a 1.000 animales sin repetir.'
    : dose.trim() && (amount == null || amount <= 0) ? 'Ingresá una dosis positiva por animal.'
    : supply && (amount == null || amount <= 0) ? `Ingresá la dosis por animal en ${supply.unit}.`
    : supply && batch && total != null && total > batch.quantity ? 'El consumo total supera el stock confirmado de la partida.'
    : supply && batch?.expiresAt != null && batch.expiresAt < Date.now() ? 'La partida está vencida. Elegí otra.' : null);
  const valid = !error && !saving && !catalog.loading && catalog.operations.some(row => row.id === operationId) &&
    (!supply || (batch != null && total != null && Number.isFinite(total) && total > 0));
  async function save() {
    if (!valid) return;
    await capture(async ({key, fecha}) => {
      setSaving(true);
      try {
        await useCommandQueue.getState().enqueue('health.apply-many', {animal_ids: [...ids], operation_id: operationId,
          dosis: amount, fecha, insumo_id: supply?.id ?? null, partida_id: supply ? batchId : null}, key);
        onCaptured([...ids]);
      } catch (cause) {
        Alert.alert('Aplicación pendiente', nativeUserMessage(cause, 'health.batch.capture', 'No se pudo conservar la captura.'));
      } finally {setSaving(false);}
    });
  }
  return {...catalog, supply, batches, operationId, batchId, dose, saving, valid, error, total, save, setDose, setBatchId,
    selectOperation: (id: string) => {setOperationId(id); setBatchId(''); setDose('');}, confirmedAt: snapshot.asOf};
}
