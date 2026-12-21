import React, {useEffect, useMemo, useRef} from 'react';
import {BottomSheetModal} from '@gorhom/bottom-sheet';
import type {QueueItem} from '@store/scanStore';
import {useBulkRegistration} from './hooks/useBulkRegistration';
import {useRegistrationLots} from './hooks/useRegistrationLots';
import {BulkRfidSelection} from './components/BulkRfidSelection';
import {BulkAnimalData} from './components/BulkAnimalData';
import {styles} from './components/bulkRegistrationStyles';
interface Props {visible: boolean; unknownItems: QueueItem[]; onClose: () => void}
export function BulkRegistrationSheet({visible, unknownItems, onClose}: Props) {
  const sheet = useRef<BottomSheetModal>(null);
  const snapPoints = useMemo(() => ['60%', '95%'], []);
  const form = useBulkRegistration(visible, unknownItems, onClose);
  const {lots, error} = useRegistrationLots(visible);
  useEffect(() => {
    if (visible) sheet.current?.present();
    else sheet.current?.dismiss();
  }, [visible]);
  return (
    <BottomSheetModal ref={sheet} index={0} snapPoints={snapPoints} enableDynamicSizing={false}
      backgroundStyle={styles.sheet} handleIndicatorStyle={styles.indicator} onDismiss={onClose} enablePanDownToClose>
      {form.step === 'select-rfids' ? (
        <BulkRfidSelection unknownItems={unknownItems} selectedRfids={form.selectedRfids}
          onToggle={form.handleToggleRfid} onSelectAll={form.handleSelectAll} onContinue={form.handleContinue}/>
      ) : (
        <BulkAnimalData count={form.selectedRfids.size} category={form.categoriaSeleccionada}
          lots={lots} error={error} lotId={form.loteId} saving={form.saving}
          onBack={() => form.setStep('select-rfids')} onLot={form.setLoteId} onRegister={form.handleRegister}
          onCategory={category => {form.triggerSelection(); form.setCategoriaSeleccionada(category);}}/>
      )}
    </BottomSheetModal>
  );
}
