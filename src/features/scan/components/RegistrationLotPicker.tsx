import React from 'react';
import {View, Text, TouchableOpacity, StyleSheet} from 'react-native';
import type {RegistrationLot} from '../hooks/useRegistrationLots';
import {colors, spacing} from '@theme/index';
interface Props {
  lots: RegistrationLot[];
  selected: string | null;
  onSelect: (id: string | null) => void;
  error: string | null;
}
/** Assignment is optional; an unassigned animal remains visible in inventory. */
export function RegistrationLotPicker({lots, selected, onSelect, error}: Props) {
  return <View style={{gap: spacing.sm}}>
    <Text style={{color: colors.textSecondary}}>LOTE (OPCIONAL)</Text>
    {error && <Text style={{color: colors.error}}>{error}</Text>}
    <View style={{flexDirection: 'row', flexWrap: 'wrap', gap: spacing.sm}}>
      {[{id: null, nombre: 'Sin lote'}, ...lots].map(lot => <TouchableOpacity
        key={lot.id ?? 'unassigned'} accessibilityRole="button" accessibilityState={{selected: selected === lot.id}}
        onPress={() => onSelect(lot.id)} style={[styles.option, selected === lot.id && {borderColor: colors.primary}]}>
        <Text style={{color: selected === lot.id ? colors.primary : colors.textPrimary}}>{lot.nombre}</Text>
      </TouchableOpacity>)}
    </View>
    <Text style={{color: colors.textSecondary}}>Podés asignar el lote después desde el inventario.</Text>
  </View>;
}
const styles = StyleSheet.create({option: {borderWidth: 1, borderColor: colors.border, borderRadius: 10,
  padding: spacing.md, minHeight: 48, justifyContent: 'center'}});
