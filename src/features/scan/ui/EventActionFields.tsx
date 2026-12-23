import React from 'react';
import {View, Text, TextInput, TouchableOpacity} from 'react-native';
import {CATEGORIAS_HEMBRA, CATEGORIAS_MACHO} from '@core/constants/categories';
import {colors} from '@theme/index';
import type {EventFieldsProps} from '../model/eventAction';
import {eventActionStyles as styles} from './eventActionStyles';
import {TactoFields} from './TactoFields';

export function EventActionFields(props: EventFieldsProps) {
  const {action, peso, notas, lotes, currentLoteId, loteDestinoId, categoria, sexo,
    setPeso, setNotas, setLoteDestinoId, setCategoria} = props;
  return <>
    {action === 'PESAJE' && <View style={styles.fieldSection}>
      <Text style={styles.fieldLabel}>PESO (kg)</Text>
      <TextInput style={styles.textInput} placeholder="Ej: 320" placeholderTextColor={colors.textDisabled}
        keyboardType="numeric" value={peso} onChangeText={setPeso} returnKeyType="done" />
    </View>}
    {action === 'CAMBIO_LOTE' && <View style={styles.fieldSection}>
      <Text style={styles.fieldLabel}>LOTE DESTINO</Text>
      <View style={styles.loteGrid}>{lotes.filter(lote => lote.id !== currentLoteId).map(lote =>
        <TouchableOpacity key={lote.id} accessibilityRole="button" onPress={() => setLoteDestinoId(lote.id)}
          style={[styles.loteOption, loteDestinoId === lote.id && styles.loteOptionSelected]}>
          <Text style={[styles.loteOptionText, loteDestinoId === lote.id && styles.loteOptionTextSelected]}>{lote.nombre}</Text>
        </TouchableOpacity>)}</View>
      {!lotes.some(lote => lote.id !== currentLoteId) && <Text style={styles.actionLabel}>Creá o sincronizá otro lote antes de trasladar.</Text>}
    </View>}
    {action === 'TACTO' && <TactoFields value={props.tactoResultado} onChange={props.setTactoResultado} />}
    {action === 'CAMBIO_CATEGORIA' && <View style={styles.fieldSection}>
      <Text style={styles.fieldLabel}>NUEVA CATEGORÍA</Text>
      <View style={styles.loteGrid}>{(sexo === 'M' ? CATEGORIAS_MACHO : sexo === 'H' ? CATEGORIAS_HEMBRA : []).map(cat =>
        <TouchableOpacity key={cat} accessibilityRole="button" onPress={() => setCategoria(cat)}
          style={[styles.loteOption, categoria === cat && styles.loteOptionSelected]}>
          <Text style={[styles.loteOptionText, categoria === cat && styles.loteOptionTextSelected]}>{cat}</Text>
        </TouchableOpacity>)}</View>
    </View>}
    {action && action !== 'PESAJE' && action !== 'CAMBIO_CATEGORIA' && <View style={styles.fieldSection}>
      <Text style={styles.fieldLabel}>NOTAS (opcional)</Text>
      <TextInput style={[styles.textInput, styles.textInputMultiline]} placeholder="Observaciones..."
        placeholderTextColor={colors.textDisabled} multiline value={notas} onChangeText={setNotas} maxLength={2000} />
    </View>}
  </>;
}
