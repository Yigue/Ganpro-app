import React, {useEffect, useMemo, useRef} from 'react';
import {Text, View} from 'react-native';
import {BottomSheetModal, BottomSheetScrollView} from '@gorhom/bottom-sheet';
import {Button} from '@shared/components/Button';
import {colors} from '@theme/index';
import type {TreatmentProps} from './model/treatment';
import {useTreatmentForm} from './hooks/useTreatmentForm';
import {TreatmentFields} from './ui/TreatmentFields';
import {treatmentStyles as styles} from './ui/treatmentStyles';
export function TratamientoFormModal(props: TreatmentProps) {
  const modal = useRef<BottomSheetModal>(null);
  const snapPoints = useMemo(() => ['75%', '95%'], []);
  const form = useTreatmentForm(props);
  useEffect(() => {
    if (props.visible) modal.current?.present(); else modal.current?.dismiss();
  }, [props.visible]);
  return <BottomSheetModal ref={modal} index={0} snapPoints={snapPoints} enableDynamicSizing={false}
    backgroundStyle={styles.sheet} handleIndicatorStyle={styles.indicator} onDismiss={props.onClose}
    enablePanDownToClose={!form.saving} enableDismissOnClose={!form.saving}>
    <BottomSheetScrollView contentContainerStyle={styles.content} keyboardShouldPersistTaps="handled">
      <Text style={styles.title}>Registrar Tratamiento</Text>
      <Text style={{color: colors.textSecondary}}>La aplicación queda pendiente hasta confirmar producto, dosis y destinatarios en el servidor.</Text>
      {form.confirmedAt != null && <Text style={{color: colors.textSecondary}}>Referencias confirmadas al {new Date(form.confirmedAt).toLocaleString('es-AR')}.</Text>}
      {!form.authorized && <Text accessibilityRole="alert" style={{color: colors.warning}}>Autorizá el teléfono y sincronizá desde Ajustes antes de preparar tratamientos.</Text>}
      <View pointerEvents={form.saving ? 'none' : 'auto'}><TreatmentFields {...form} /></View>
      <Button label="REGISTRAR TRATAMIENTO" onPress={form.save} size="lg" disabled={!form.canSave}
        loading={form.saving} style={styles.saveButton} />
    </BottomSheetScrollView>
  </BottomSheetModal>;
}
