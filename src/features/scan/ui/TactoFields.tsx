import React from 'react';
import {View, Text, TouchableOpacity} from 'react-native';
import type {TactoResultado} from '../model/eventAction';
import {eventActionStyles as styles} from './eventActionStyles';
interface Props {value: TactoResultado | null; onChange: (value: TactoResultado | null) => void}
export function TactoFields({value, onChange}: Props) {
  return <View style={styles.fieldSection}>
    <Text style={styles.fieldLabel}>RESULTADO DEL TACTO</Text>
    <View style={styles.tactoRow}>{(['prenada', 'vacia'] as const).map(result =>
      <TouchableOpacity key={result} accessibilityRole="button" accessibilityState={{selected: value === result}}
        onPress={() => onChange(value === result ? null : result)}
        style={[styles.tactoBtn, value === result && (result === 'prenada' ? styles.tactoBtnPrenada : styles.tactoBtnVacia)]}>
        <Text style={styles.tactoBtnText}>{result === 'prenada' ? 'Preñada' : 'Vacía'}</Text>
      </TouchableOpacity>)}</View>
    <Text style={styles.actionLabel}>Observación de campo: conserva la categoría y las existencias del animal.</Text>
    <Text style={styles.actionLabel}>Para actualizar el ciclo y los indicadores reproductivos, registrá el diagnóstico en Reproducción del dashboard.</Text>
  </View>;
}
