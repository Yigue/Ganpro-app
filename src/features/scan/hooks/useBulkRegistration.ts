import {useCallback, useEffect, useState} from 'react';
import {Alert} from 'react-native';
import {registerAnimals, RegistrationValidationError} from '@data/repositories/registration';
import {useDatabase} from '@shared/hooks/useDatabase';
import {useHapticFeedback} from '@shared/hooks/useHapticFeedback';
import {CATEGORIAS_MACHO, ESTADO, type CategoriaType} from '@core/constants/categories';
import {recordNativeFailure} from '@shared/utils/nativeFailure';
import {useScanStore, type QueueItem} from '@store/scanStore';
type RegistrationStep = 'select-rfids' | 'fill-data';
/** Local intake commits identities and initial events atomically; no cash or health effect. */
export function useBulkRegistration(visible: boolean, unknownItems: QueueItem[], onClose: () => void) {
  const database = useDatabase();
  const { triggerSuccess, triggerSelection } = useHapticFeedback();
  const hydrateQueueItem = useScanStore(s => s.hydrateQueueItem);

  const [step, setStep] = useState<RegistrationStep>('select-rfids');
  const [selectedRfids, setSelectedRfids] = useState<Set<string>>(new Set());
  const [categoriaSeleccionada, setCategoriaSeleccionada] = useState<CategoriaType | null>(null);
  const [loteId, setLoteId] = useState<string | null>(null);
  const [saving, setSaving] = useState(false);

  useEffect(() => {
    if (visible) {
      setStep('select-rfids');
      setSelectedRfids(new Set());
      setCategoriaSeleccionada(null);
      setLoteId(null);
    }
  }, [visible, database]);

  const handleToggleRfid = useCallback((rfid: string) => {
    triggerSelection();
    setSelectedRfids(prev => {
      const next = new Set(prev);
      if (next.has(rfid)) {
        next.delete(rfid);
      } else {
        next.add(rfid);
      }
      return next;
    });
  }, [triggerSelection]);

  const handleSelectAll = useCallback(() => {
    triggerSelection();
    setSelectedRfids(previous => previous.size === unknownItems.length ? new Set() : new Set(unknownItems.map(i => i.rfid)));
  }, [unknownItems, triggerSelection]);

  const handleContinue = useCallback(() => {
    if (selectedRfids.size === 0) return;
    setStep('fill-data');
  }, [selectedRfids]);

  const handleRegister = useCallback(async () => {
    if (!categoriaSeleccionada || selectedRfids.size === 0) return;

    setSaving(true);
    try {
      const rfidsArray = Array.from(selectedRfids);
      const sexo: 'M' | 'H' = (CATEGORIAS_MACHO as readonly string[]).includes(categoriaSeleccionada)
        ? 'M'
        : 'H';

      const created = await registerAnimals(database,rfidsArray,{
        sexo, categoria:categoriaSeleccionada, estado:'ACTIVO', loteId,
      });

      created.forEach((animal, idx) => {
        hydrateQueueItem(rfidsArray[idx], {
          status: 'pending',
          animalId: animal.id,
          categoria: categoriaSeleccionada,
          estado: ESTADO.ACTIVO,
        });
      });

      triggerSuccess();
      onClose();
    } catch (error) {
      const message = error instanceof RegistrationValidationError ? error.message :
        `No se pudieron guardar los animales. Conservá las lecturas y reintentá. Referencia: ${recordNativeFailure(error, 'registration.bulk')}`;
      Alert.alert('Revisá el alta', message);
    } finally {
      setSaving(false);
    }
  }, [
    categoriaSeleccionada,
    loteId,
    selectedRfids,
    database,
    hydrateQueueItem,
    triggerSuccess,
    onClose,
  ]);

  return {step, setStep, selectedRfids, categoriaSeleccionada, setCategoriaSeleccionada,
    loteId, setLoteId, saving, triggerSelection, handleToggleRfid, handleSelectAll, handleContinue, handleRegister};
}
