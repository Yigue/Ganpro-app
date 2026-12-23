import React, {useCallback, useEffect, useMemo, useRef, useState} from 'react';
import {Text, TextInput, Alert, View} from 'react-native';
import {BottomSheetModal, BottomSheetScrollView} from '@gorhom/bottom-sheet';
import {Button} from '@shared/components/Button';
import {useDatabase} from '@shared/hooks/useDatabase';
import {useHapticFeedback} from '@shared/hooks/useHapticFeedback';
import {useCommandCapture} from '@shared/hooks/useCommandCapture';
import {FinancieroRepository} from '@data/repositories/FinancieroRepository';
import {nativeUserMessage} from '@shared/utils/nativeUserMessage';
import {parseDecimal} from '@shared/utils/numericInput';
import {colors} from '@theme/index';
import {sheetStyles} from './financialSheetStyles';
const PriceInput = ({ label, value, onChange }: { label: string; value: string; onChange: (v: string) => void }) => (
    <>
      <Text style={sheetStyles.fieldLabel}>{label} ($/kg)</Text>
      <TextInput
        style={sheetStyles.input}
        placeholder="0"
        placeholderTextColor={colors.textDisabled}
        keyboardType="numeric"
        value={value}
        onChangeText={onChange}
      />
    </>
  );

export function PrecioMercadoModal({ visible, onClose }: { visible: boolean; onClose: () => void }) {
  const bottomSheetRef = useRef<BottomSheetModal>(null);
  const snapPoints = useMemo(() => ['65%'], []);
  const db = useDatabase();
  const capture = useCommandCapture(visible);
  const { triggerSuccess } = useHapticFeedback();

  const [novillo, setNovillo] = useState('');
  const [ternero, setTernero] = useState('');
  const [vaca, setVaca] = useState('');
  const [vacaDescarte, setVacaDescarte] = useState('');
  const [saving, setSaving] = useState(false);

  useEffect(() => {
    if (visible) {
      bottomSheetRef.current?.present();
      setNovillo('');
      setTernero('');
      setVaca('');
      setVacaDescarte('');
    } else {
      bottomSheetRef.current?.dismiss();
    }
  }, [visible]);

  const handleSave = useCallback(async () => {
    if ((parseDecimal(novillo)??0)<=0 || [ternero,vaca,vacaDescarte].some(value=>value.trim()&&(parseDecimal(value)??0)<=0)) { Alert.alert('Revisá los precios', 'Ingresá precios positivos. Podés usar coma decimal.'); return; }
    await capture(async ({fecha}) => {
    setSaving(true);
    try {
      const repo = new FinancieroRepository(db);
      await repo.upsertPrecioMercado({
        fecha,
        novilloKg: parseDecimal(novillo)!,
        terneroKg: ternero ? parseDecimal(ternero)! : undefined,
        vacaKg: vaca ? parseDecimal(vaca)! : undefined,
        vacaDescarteKg: vacaDescarte ? parseDecimal(vacaDescarte)! : undefined,
        fuente: 'MANUAL',
      });
      triggerSuccess();
      onClose();
    } catch (error) {
      Alert.alert('Error', nativeUserMessage(error, 'FinancieroScreen.save', 'No se pudo guardar los precios.'));
    } finally {
      setSaving(false);
    }
    });
  }, [novillo, ternero, vaca, vacaDescarte, db, triggerSuccess, onClose, capture]);


  return (
    <BottomSheetModal
      ref={bottomSheetRef}
      index={0}
      snapPoints={snapPoints}
      enableDynamicSizing={false}
      backgroundStyle={sheetStyles.sheet}
      handleIndicatorStyle={sheetStyles.indicator}
      onDismiss={onClose}
      enablePanDownToClose={!saving}
      enableDismissOnClose={!saving}
    >
      <BottomSheetScrollView contentContainerStyle={sheetStyles.content} keyboardShouldPersistTaps="handled">
        <Text style={sheetStyles.title}>Precios de Mercado</Text>
        <View pointerEvents={saving ? 'none' : 'auto'}>
        <PriceInput label="NOVILLO *" value={novillo} onChange={setNovillo} />
        <PriceInput label="TERNERO" value={ternero} onChange={setTernero} />
        <PriceInput label="VACA" value={vaca} onChange={setVaca} />
        <PriceInput label="VACA DESCARTE" value={vacaDescarte} onChange={setVacaDescarte} />
        </View>
        <Button
          label="GUARDAR PRECIOS"
          onPress={handleSave}
          size="lg"
          disabled={!novillo}
          loading={saving}
          style={sheetStyles.saveButton}
        />
      </BottomSheetScrollView>
    </BottomSheetModal>
  );
}

