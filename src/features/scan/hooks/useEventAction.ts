import {useEffect, useRef, useState} from 'react';
import {Alert} from 'react-native';
import {randomUUID} from 'expo-crypto';
import {useDatabase} from '@shared/hooks/useDatabase';
import {useHapticFeedback} from '@shared/hooks/useHapticFeedback';
import {nativeUserMessage} from '@shared/utils/nativeUserMessage';
import {positiveWeight} from '@shared/utils/numericInput';
import {AnimalRepository} from '@data/repositories/AnimalRepository';
import {EventoRepository} from '@data/repositories/EventoRepository';
import {canCaptureTacto} from '@data/repositories/eventCapture';
import type {CategoriaType} from '@core/constants/categories';
import type {EventActionProps, LocalAction, TactoResultado} from '../model/eventAction';
import {useEventAnimalData} from './useEventAnimalData';

export function useEventAction({visible, rfid, onClose}: EventActionProps) {
  const database = useDatabase();
  const {triggerSelection, triggerSuccess} = useHapticFeedback();
  const {animal, lotes, withdrawal, loading, error} = useEventAnimalData(visible, rfid);
  const [action, setAction] = useState<LocalAction | null>(null);
  const [peso, setPeso] = useState('');
  const [notas, setNotas] = useState('');
  const [loteDestinoId, setLoteDestinoId] = useState<string | null>(null);
  const [categoria, setCategoria] = useState<CategoriaType | null>(null);
  const [tactoResultado, setTactoResultado] = useState<TactoResultado | null>(null);
  const [saving, setSaving] = useState(false);
  const locked = useRef(false);
  const capture = useRef<{captureId: string; timestamp: number} | null>(null);
  useEffect(() => {
    if (!visible) return;
    setAction(null); setPeso(''); setNotas(''); setLoteDestinoId(null);
    setCategoria(null); setTactoResultado(null); capture.current = null;
  }, [visible, rfid]);
  const tactoAllowed = canCaptureTacto(animal);
  const canSave = !loading && !error && animal?.estado === 'ACTIVO' && action !== null &&
    action !== 'VACUNACION' && !saving &&
    (action !== 'PESAJE' || positiveWeight(peso) != null) &&
    (action !== 'CAMBIO_LOTE' || loteDestinoId !== null) &&
    (action !== 'CAMBIO_CATEGORIA' || categoria !== null) &&
    (action !== 'TACTO' || (tactoAllowed && tactoResultado !== null));

  async function save() {
    if (!canSave || locked.current || !animal) return;
    locked.current = true;
    setSaving(true);
    try {
      const animalRepo = new AnimalRepository(database);
      const eventRepo = new EventoRepository(database);
      if (action === 'CAMBIO_CATEGORIA' && categoria) {
        await animalRepo.updateCategoria(animal, categoria);
      } else if (action === 'CAMBIO_LOTE' && loteDestinoId) {
        await animalRepo.transferToLote(animal, loteDestinoId, notas);
      } else {
        capture.current ??= {captureId: randomUUID(), timestamp: Date.now()};
        const base = {animalId: animal.id, notas, ...capture.current};
        if (action === 'TACTO' && tactoResultado) {
          await eventRepo.create({...base, tipo: 'TACTO', tactoResultado});
        } else if (action === 'PESAJE') {
          const weight = positiveWeight(peso);
          if (weight == null) return;
          await eventRepo.create({...base, tipo: 'PESAJE', valor: weight});
        } else if (action === 'OTRO') {
          await eventRepo.create({...base, tipo: 'OTRO'});
        } else return;
      }
      triggerSuccess();
      onClose();
    } catch (cause) {
      Alert.alert('Revisá el evento', nativeUserMessage(cause, 'event.save', 'No se pudo guardar el evento.'));
    } finally {
      locked.current = false;
      setSaving(false);
    }
  }
  return {
    loading, error, saving, canSave, save, action, withdrawalUntil: withdrawal?.fechaFinCarencia ?? null,
    label: animal?.idCaravana.trim() ? animal.idCaravana : rfid, tactoAllowed,
    selectAction: (value: LocalAction) => {triggerSelection(); setAction(value);},
    fields: {action, peso, notas, lotes: lotes.map(lote => ({id: lote.id, nombre: lote.nombre})),
      currentLoteId: animal?.loteId ?? null, loteDestinoId, categoria, sexo: animal?.sexo ?? null,
      tactoResultado, setPeso, setNotas, setLoteDestinoId, setCategoria, setTactoResultado},
  };
}
