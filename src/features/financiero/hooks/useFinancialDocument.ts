import {useEffect, useState} from 'react';
import {Alert} from 'react-native';
import {useServerState} from '@store/serverStateStore';
import {useCommandQueue} from '@store/commandQueueStore';
import {useCommandCapture} from '@shared/hooks/useCommandCapture';
import {useHapticFeedback} from '@shared/hooks/useHapticFeedback';
import {nativeUserMessage, NativeValidationError} from '@shared/utils/nativeUserMessage';
import {documentAmount, emptyFinancialDraft, financialDocumentSchema, type FinancialDraft} from '../model/documentInput';
export function useFinancialDocument(visible: boolean, onClose: () => void) {
  const [draft, setDraft] = useState<FinancialDraft>(emptyFinancialDraft);
  const [saving, setSaving] = useState(false);
  const capture = useCommandCapture(visible);
  const {triggerSuccess} = useHapticFeedback();
  const snapshot = useServerState();
  const authorized = snapshot.deviceId != null && snapshot.role != null;
  useEffect(() => {if (visible) setDraft({...emptyFinancialDraft});}, [visible]);
  const amount = documentAmount(draft.monto);
  const canSave = authorized && !saving && amount != null && draft.counterparty.trim().length > 0 &&
    ['SANIDAD', 'NUTRICION', 'ALQUILER', 'OTRO'].includes(draft.categoria) && draft.counterparty.length <= 200 &&
    draft.descripcion.length <= 2000 && draft.dteNumero.length <= 120;
  async function save() {
    if (!canSave || amount == null) return;
    await capture(async ({key, fecha}) => {
      setSaving(true);
      try {
        const parsed = financialDocumentSchema.safeParse({tipo: draft.tipo, categoria: draft.categoria, monto: amount,
          fecha, vencimiento: fecha, contraparte: draft.counterparty, descripcion: draft.descripcion, dte_numero: draft.dteNumero});
        if (!parsed.success) throw new NativeValidationError('Revisá el importe, el tercero y los datos del comprobante.');
        await useCommandQueue.getState().enqueue('finance.document', parsed.data, key);
        triggerSuccess(); onClose();
      } catch (cause) {
        Alert.alert('Revisá el comprobante', nativeUserMessage(cause, 'finance.capture', 'No se pudo conservar el comprobante.'));
      } finally {setSaving(false);}
    });
  }
  function update<Key extends keyof FinancialDraft>(key: Key, value: FinancialDraft[Key]) {
    setDraft(previous => ({...previous, [key]: value}));
  }
  return {...draft, saving, authorized, canSave, handleSave: save,
    setTipo: (value: FinancialDraft['tipo']) => update('tipo', value), setCategoria: (value: string) => update('categoria', value),
    setMonto: (value: string) => update('monto', value), setDescripcion: (value: string) => update('descripcion', value),
    setCounterparty: (value: string) => update('counterparty', value), setDteNumero: (value: string) => update('dteNumero', value)};
}
