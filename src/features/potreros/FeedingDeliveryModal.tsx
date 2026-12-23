import React, {useEffect, useRef} from 'react';
import {Text, TextInput, TouchableOpacity, View} from 'react-native';
import {BottomSheetModal, BottomSheetScrollView} from '@gorhom/bottom-sheet';
import {Button} from '@shared/components/Button';
import {colors, spacing} from '@theme/index';
import {useFeedingDelivery} from './hooks/useFeedingDelivery';
interface Props {visible: boolean; onClose: () => void}
export function FeedingDeliveryModal({visible, onClose}: Props) {
  const sheet = useRef<BottomSheetModal>(null);
  const form = useFeedingDelivery(visible, onClose);
  useEffect(() => {if (visible) sheet.current?.present(); else sheet.current?.dismiss();}, [visible]);
  function choices(rows: {id: string; nombre: string}[], selected: string | null, choose: (id: string) => void) {
    return <View style={{flexDirection: 'row', flexWrap: 'wrap', gap: spacing.sm}}>{rows.map(row => <TouchableOpacity
      key={row.id} accessibilityRole="button" accessibilityState={{selected: selected === row.id}}
      onPress={() => choose(row.id)} style={{padding: spacing.md, borderWidth: 1, borderRadius: 10,
        borderColor: selected === row.id ? colors.primary : colors.border}}>
      <Text style={{color: colors.textPrimary}}>{row.nombre}</Text>
    </TouchableOpacity>)}</View>;
  }
  const input = {color: colors.textPrimary, borderColor: colors.border, borderWidth: 1, padding: spacing.md, borderRadius: 10};
  return <BottomSheetModal ref={sheet} snapPoints={['75%', '95%']} onDismiss={onClose} enableDynamicSizing={false}
    backgroundStyle={{backgroundColor: colors.background}} enablePanDownToClose={!form.saving} enableDismissOnClose={!form.saving}>
    <BottomSheetScrollView keyboardShouldPersistTaps="handled" contentContainerStyle={{padding: spacing.lg, gap: spacing.md}}>
      <Text style={{fontSize: 24, color: colors.textPrimary}}>Registrar entrega de alimento</Text>
      <View pointerEvents={form.saving ? 'none' : 'auto'} style={{gap: spacing.md}}>
      <Text style={{color: colors.textSecondary}}>Lote y potrero con hacienda registrada</Text>
      {choices(form.targets, form.targetId, form.setTarget)}
      {!form.targets.length && <Text style={{color: colors.textSecondary}}>Sin destinos disponibles. Sincronizá y verificá la ubicación de la hacienda.</Text>}
      <Text style={{color: colors.textSecondary}}>Fórmula administrada en el dashboard</Text>
      {choices(form.recipes, form.recipeId, form.setRecipe)}
      {!form.recipes.length && <Text style={{color: colors.textSecondary}}>Sin fórmulas activas. Configurá la composición desde Nutrición del dashboard y sincronizá.</Text>}
      <Text style={{color: colors.textPrimary}}>Cantidad total entregada (kg tal cual)</Text>
      <TextInput accessibilityLabel="Kg totales entregados" style={input} keyboardType="decimal-pad" value={form.kg} onChangeText={form.setKg}/>
      <Text style={{color: colors.textSecondary}}>Fecha efectiva: momento de captura. La fórmula, materia seca y costo se validan al confirmar.</Text>
      <TextInput accessibilityLabel="Notas de la entrega" placeholder="Notas" placeholderTextColor={colors.textSecondary} style={input} value={form.notes} onChangeText={form.setNotes} maxLength={2000}/>
      </View>
      {form.error && <Text accessibilityRole="alert" style={{color: colors.error}}>{form.error}</Text>}
      <Button label="CONSERVAR ENTREGA" onPress={() => {void form.save();}} loading={form.saving}
        disabled={!form.targetId || !form.recipeId || !form.kg}/>
    </BottomSheetScrollView>
  </BottomSheetModal>;
}
