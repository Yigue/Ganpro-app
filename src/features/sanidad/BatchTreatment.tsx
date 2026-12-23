import React from 'react';
import {View, Text, TextInput, TouchableOpacity} from 'react-native';
import {Button} from '@shared/components/Button';
import {colors} from '@theme/index';
import {useBatchTreatment} from './hooks/useBatchTreatment';
export function BatchTreatment({ids, onCaptured}: {ids: string[]; onCaptured: (ids: string[]) => void}) {
  const form = useBatchTreatment(ids, onCaptured);
  return <View style={{gap: 12}}>
    <Text style={{color: colors.textPrimary}}>Producto aplicado a {ids.length} animales</Text>
    {form.confirmedAt != null && <Text style={{color: colors.textSecondary}}>Referencias confirmadas al {new Date(form.confirmedAt).toLocaleString('es-AR')}</Text>}
    {form.error && <Text accessibilityRole="alert" style={{color: colors.error}}>{form.error}</Text>}
    {form.loading && <Text style={{color: colors.textSecondary}}>Consultando catálogo…</Text>}
    <View pointerEvents={form.saving ? 'none' : 'auto'} style={{gap: 12}}>
      {form.operations.map(operation => <TouchableOpacity key={operation.id} accessibilityRole="button" onPress={() => form.selectOperation(operation.id)}>
        <Text style={{color: operation.id === form.operationId ? colors.primary : colors.textPrimary, padding: 8}}>{operation.nombre}</Text>
      </TouchableOpacity>)}
      {form.batches.map(batch => {
        const expired = batch.expiresAt != null && batch.expiresAt < Date.now();
        return <TouchableOpacity key={batch.id} accessibilityRole="button" disabled={expired}
          accessibilityState={{disabled: expired, selected: batch.id === form.batchId}} onPress={() => form.setBatchId(batch.id)}>
          <Text style={{color: batch.id === form.batchId ? colors.primary : colors.textPrimary}}>
            {batch.name} · {batch.quantity} {form.supply?.unit} {expired ? '· VENCIDA' : ''}</Text>
        </TouchableOpacity>;
      })}
      <Text style={{color: colors.textPrimary}}>Dosis por animal {form.supply?.unit ?? '(opcional para procedimiento sin insumo)'}</Text>
      <TextInput accessibilityLabel="Dosis por animal" keyboardType="decimal-pad" value={form.dose} onChangeText={form.setDose}
        style={{color: colors.textPrimary, padding: 12, borderWidth: 1, borderColor: colors.border}} />
      {form.supply && form.total != null && <Text style={{color: colors.textSecondary}}>Consumo total: {form.total} {form.supply.unit} · {ids.length} animales</Text>}
    </View>
    <Text style={{color: colors.textSecondary}}>La solicitud queda pendiente. Producto, partida, existencias, costo y destinatarios se confirman juntos al conectar.</Text>
    <Button label="Conservar aplicación" disabled={!form.valid} loading={form.saving} onPress={form.save} />
  </View>;
}
