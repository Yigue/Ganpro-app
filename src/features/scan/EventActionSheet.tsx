import React, {useEffect, useMemo, useRef} from 'react';
import {Text, View} from 'react-native';
import {BottomSheetModal, BottomSheetScrollView} from '@gorhom/bottom-sheet';
import {TratamientoFormModal} from '@features/sanidad/TratamientoFormModal';
import {Button} from '@shared/components/Button';
import {colors} from '@theme/index';
import type {EventActionProps} from './model/eventAction';
import {useEventAction} from './hooks/useEventAction';
import {EventActionChoices} from './ui/EventActionChoices';
import {EventActionFields} from './ui/EventActionFields';
import {EventWithdrawalBanner} from './ui/EventWithdrawalBanner';
import {eventActionStyles as styles} from './ui/eventActionStyles';

export function EventActionSheet(props: EventActionProps) {
  const modal = useRef<BottomSheetModal>(null);
  const snapPoints = useMemo(() => ['55%', '90%'], []);
  const form = useEventAction(props);
  useEffect(() => {
    if (props.visible) modal.current?.present();
    else modal.current?.dismiss();
  }, [props.visible, props.rfid]);
  return <BottomSheetModal ref={modal} index={0} snapPoints={snapPoints} enableDynamicSizing={false}
    backgroundStyle={styles.sheet} handleIndicatorStyle={styles.indicator} onDismiss={props.onClose}
    enablePanDownToClose={!form.saving} enableDismissOnClose={!form.saving}>
    <BottomSheetScrollView contentContainerStyle={styles.content} keyboardShouldPersistTaps="handled">
      <Text style={styles.title}>Registrar Evento</Text>
      <Text style={styles.rfidText}>{form.label}</Text>
      {form.action === 'VACUNACION' && <TratamientoFormModal visible initialRfid={props.rfid}
        onClose={() => {form.selectAction('OTRO'); props.onClose();}} />}
      {form.withdrawalUntil != null && <EventWithdrawalBanner until={form.withdrawalUntil} />}
      {form.loading && <Text style={{color: colors.textSecondary}}>Consultando la ficha y el retiro…</Text>}
      {form.error && <Text accessibilityRole="alert" style={{color: colors.error}}>{form.error}</Text>}
      <EventActionChoices selected={form.action} withdrawal={form.withdrawalUntil != null}
        tactoAllowed={form.tactoAllowed} saving={form.saving || form.loading || !!form.error} onSelect={form.selectAction} />
      <View pointerEvents={form.saving ? 'none' : 'auto'}>
        <EventActionFields {...form.fields} />
      </View>
      <Button label="REGISTRAR EVENTO" onPress={form.save} size="lg" disabled={!form.canSave}
        loading={form.saving} style={styles.saveButton} />
    </BottomSheetScrollView>
  </BottomSheetModal>;
}
