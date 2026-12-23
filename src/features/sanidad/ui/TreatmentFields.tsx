import React from 'react';
import {View, Text, TextInput, TouchableOpacity, ScrollView} from 'react-native';
import {colors} from '@theme/index';
import type {useTreatmentForm} from '../hooks/useTreatmentForm';
import {treatmentStyles as styles} from './treatmentStyles';
type Props = ReturnType<typeof useTreatmentForm>;
/** View-only fields; confirmed catalog/animal data and actions are supplied by the container. */
export function TreatmentFields(form: Props) {
  const {lookup, catalog, selectedOpId, supply, batchId, batches} = form;
  const selected = catalog.operations.find(op => op.id === selectedOpId);
  return <>
    <Text style={styles.fieldLabel}>CARAVANA ANIMAL</Text>
    <View style={styles.rfidRow}>
      <TextInput style={[styles.input, {flex: 1}]} placeholder="Ej: ARG001234" placeholderTextColor={colors.textDisabled}
        value={lookup.rfid} onChangeText={lookup.setRfid} autoCapitalize="characters" returnKeyType="search"
        onSubmitEditing={() => void lookup.lookup()} />
      <TouchableOpacity accessibilityRole="button" style={styles.searchBtn} onPress={() => void lookup.lookup()}>
        <Text style={styles.searchBtnText}>Buscar</Text>
      </TouchableOpacity>
    </View>
    {lookup.loading && <Text style={styles.animalFoundSub}>Buscando animal…</Text>}
    {lookup.error && <Text accessibilityRole="alert" style={{color: colors.error}}>{lookup.error}</Text>}
    {lookup.animal && <View style={styles.animalFound}>
      <Text style={styles.animalFoundText}>✓ {lookup.animal.label}</Text>
      <Text style={styles.animalFoundSub}>{lookup.animal.categoria} · {lookup.animal.sexo === 'M' ? 'Macho' : 'Hembra'}</Text>
    </View>}
    <Text style={styles.fieldLabel}>OPERACIÓN / MEDICAMENTO</Text>
    {catalog.loading && <Text style={styles.animalFoundSub}>Consultando catálogo…</Text>}
    {catalog.error && <Text accessibilityRole="alert" style={{color: colors.error}}>{catalog.error}</Text>}
    {!catalog.loading && !catalog.error && catalog.operations.length === 0 &&
      <Text style={styles.noMeds}>Sin operaciones en catálogo. Agregá desde Sanidad y sincronizá.</Text>}
    <ScrollView horizontal showsHorizontalScrollIndicator={false} style={styles.chipsScroll}>
      <View style={styles.chips}>{catalog.operations.map(op =>
        <TouchableOpacity key={op.id} accessibilityRole="button" accessibilityState={{selected: selectedOpId === op.id}}
          style={[styles.chip, selectedOpId === op.id && styles.chipActive]} onPress={() => form.selectOperation(op.id)}>
          <Text style={[styles.chipText, selectedOpId === op.id && styles.chipTextActive]}>{op.nombre}</Text>
          {op.diasCarencia > 0 && <Text style={styles.chipSub}>{op.diasCarencia}d carencia</Text>}
        </TouchableOpacity>)}</View>
    </ScrollView>
    {selected && <Text style={styles.medInfoText}>Carencia: {selected.diasCarencia} días</Text>}
    {supply && <View>
      <Text style={styles.fieldLabel}>PARTIDA · {supply.unit}</Text>
      {batches.length === 0 && <Text style={styles.noMeds}>Sin partidas con stock confirmado. Revisá el producto y sincronizá.</Text>}
      {batches.map(batch => {
        const expired = batch.expiresAt != null && batch.expiresAt < Date.now();
        return <TouchableOpacity key={batch.id} accessibilityRole="button" disabled={expired}
          accessibilityState={{disabled: expired, selected: batch.id === batchId}} onPress={() => form.setBatchId(batch.id)}>
          <Text style={{color: batch.id === batchId ? colors.primary : colors.textPrimary, padding: 10}}>
            {batch.name} · {batch.quantity} {supply.unit} · {expired ? 'VENCIDA · ' : ''}
            vence {batch.expiresAt ? new Date(batch.expiresAt).toLocaleDateString('es-AR') : 'Sin fecha declarada'}</Text>
        </TouchableOpacity>;
      })}
    </View>}
    <Text style={styles.fieldLabel}>{supply ? `DOSIS APLICADA (${supply.unit}) · obligatoria` : 'DOSIS APLICADA (opcional)'}</Text>
    <TextInput style={styles.input} placeholder="Ej: 5" placeholderTextColor={colors.textDisabled} keyboardType="decimal-pad"
      value={form.dosis} onChangeText={form.setDosis} />
    {form.doseError && <Text accessibilityRole="alert" style={{color: colors.error}}>{form.doseError}</Text>}
    {supply && <Text style={styles.animalFoundSub}>Cantidad total aplicada a este animal, en la unidad del insumo. No se calcula una dosis veterinaria.</Text>}
    <Text style={styles.fieldLabel}>RESPONSABLE (opcional)</Text>
    <TextInput style={styles.input} placeholder="Nombre del veterinario" placeholderTextColor={colors.textDisabled}
      value={form.responsable} onChangeText={form.setResponsable} maxLength={120} />
    <Text style={styles.fieldLabel}>NOTAS (opcional)</Text>
    <TextInput style={[styles.input, styles.inputMultiline]} placeholder="Observaciones..." placeholderTextColor={colors.textDisabled}
      multiline textAlignVertical="top" value={form.notas} onChangeText={form.setNotas} maxLength={2000} />
  </>;
}
