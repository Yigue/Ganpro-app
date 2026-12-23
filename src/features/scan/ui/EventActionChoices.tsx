import React from 'react';
import {View, Text, TouchableOpacity} from 'react-native';
import {colors} from '@theme/index';
import type {LocalAction} from '../model/eventAction';
import {eventActionStyles as styles} from './eventActionStyles';
const actions: {tipo: LocalAction; label: string; icon: string; color: string}[] = [
  {tipo: 'CAMBIO_CATEGORIA', label: 'Categoría', icon: '🏷️', color: colors.success},
  {tipo: 'PESAJE', label: 'Pesaje', icon: '⚖️', color: colors.info},
  {tipo: 'VACUNACION', label: 'Vacunación', icon: '💉', color: colors.warning},
  {tipo: 'CAMBIO_LOTE', label: 'Cambio de Lote', icon: '🔀', color: colors.primary},
  {tipo: 'TACTO', label: 'Tacto', icon: '🔬', color: colors.purple},
  {tipo: 'OTRO', label: 'Otro', icon: '📋', color: colors.textSecondary},
];
interface Props {
  selected: LocalAction | null;
  withdrawal: boolean;
  tactoAllowed: boolean;
  saving: boolean;
  onSelect: (action: LocalAction) => void;
}
export function EventActionChoices({selected, withdrawal, tactoAllowed, saving, onSelect}: Props) {
  return <View style={styles.actionsGrid}>{actions.map(action => {
    const reason = action.tipo === 'VACUNACION' && withdrawal ? 'carencia'
      : action.tipo === 'TACTO' && !tactoAllowed ? 'sólo vientres activos' : null;
    const disabled = saving || reason !== null;
    return <TouchableOpacity key={action.tipo} disabled={disabled} accessibilityRole="button"
      accessibilityLabel={action.label} accessibilityState={{disabled}}
      onPress={() => onSelect(action.tipo)} activeOpacity={0.8}
      style={[styles.actionButton, selected === action.tipo && {borderColor: action.color, backgroundColor: `${action.color}20`},
        disabled && styles.actionButtonDisabled]}>
      <Text style={styles.actionIcon}>{action.icon}</Text>
      <Text style={[styles.actionLabel, selected === action.tipo && {color: action.color}, disabled && styles.actionLabelDisabled]}>
        {action.label}</Text>
      {reason && <Text style={styles.actionDisabledTag}>{reason}</Text>}
    </TouchableOpacity>;
  })}</View>;
}
