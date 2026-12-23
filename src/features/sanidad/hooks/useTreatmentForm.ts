import {useEffect, useRef, useState} from 'react';
import {Alert} from 'react-native';
import {randomUUID} from 'expo-crypto';
import {useHapticFeedback} from '@shared/hooks/useHapticFeedback';
import {nativeUserMessage} from '@shared/utils/nativeUserMessage';
import {parseDecimal} from '@shared/utils/numericInput';
import {useServerState} from '@store/serverStateStore';
import {useCommandQueue} from '@store/commandQueueStore';
import {validateTreatment, type TreatmentProps} from '../model/treatment';
import {useTreatmentAnimal} from './useTreatmentAnimal';
import {useTreatmentCatalog} from './useTreatmentCatalog';

export function useTreatmentForm({visible, initialRfid, onClose}: TreatmentProps) {
  const lookup = useTreatmentAnimal(visible, initialRfid);
  const catalog = useTreatmentCatalog(visible);
  const snapshot = useServerState();
  const {triggerSuccess} = useHapticFeedback();
  const [selectedOpId, setSelectedOpId] = useState<string | null>(null);
  const [batchId, setBatchId] = useState<string | null>(null);
  const [dosis, setDosis] = useState('');
  const [responsable, setResponsable] = useState('');
  const [notas, setNotas] = useState('');
  const [saving, setSaving] = useState(false);
  const locked = useRef(false);
  const capture = useRef<{key: string; fecha: number} | null>(null);
  useEffect(() => {
    if (!visible) return;
    setSelectedOpId(null); setBatchId(null); setDosis(''); setResponsable(''); setNotas(''); capture.current = null;
  }, [visible, initialRfid]);
  const supply = snapshot.healthSupplies.find(row => row.operationId === selectedOpId);
  const batches = snapshot.batches.filter(row => row.supplyId === supply?.id);
  const dose = parseDecimal(dosis);
  const batch = batches.find(row => row.id === batchId);
  const doseError = dosis.trim() && (dose == null || dose <= 0) ? 'Ingresá una cantidad positiva.'
    : supply && dose == null ? `Ingresá la dosis aplicada en ${supply.unit}.`
    : supply && batch && dose != null && dose > batch.quantity ? 'La dosis supera el stock confirmado de la partida.' : null;
  const authorized = snapshot.deviceId != null && snapshot.role != null;
  const canSave = authorized && !saving && !lookup.loading && !catalog.loading && !lookup.error && !catalog.error &&
    lookup.animal?.estado === 'ACTIVO' && catalog.operations.some(row => row.id === selectedOpId) &&
    doseError == null && notas.length <= 2000 && responsable.length <= 120 &&
    (!supply || (dose != null && dose > 0 && batch != null && batch.quantity >= dose &&
      (batch.expiresAt == null || batch.expiresAt >= Date.now())));
  async function save() {
    if (!canSave || locked.current || !lookup.animal || !selectedOpId) return;
    locked.current = true; setSaving(true);
    try {
      capture.current ??= {key: randomUUID(), fecha: Date.now()};
      const data = validateTreatment({animal_id: lookup.animal.id, alcance: 'animal', operation_id: selectedOpId,
        fecha: capture.current.fecha, dosis: dose, responsable, insumo_id: supply?.id ?? null,
        partida_id: supply ? batchId : null, notas}, supply, batches);
      await useCommandQueue.getState().enqueue('health.apply', data, capture.current.key);
      triggerSuccess(); onClose();
    } catch (cause) {
      Alert.alert('Revisá el tratamiento', nativeUserMessage(cause, 'health.capture', 'No se pudo conservar el tratamiento.'));
    } finally {locked.current = false; setSaving(false);}
  }
  return {lookup, catalog, supply, batches, doseError, confirmedAt: snapshot.asOf, selectedOpId, batchId, dosis, responsable, notas, saving, authorized, canSave, save,
    setDosis, setResponsable, setNotas, setBatchId,
    selectOperation: (id: string) => {setSelectedOpId(id); setBatchId(null); setDosis('');},
  };
}
