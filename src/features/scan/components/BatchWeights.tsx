import React from 'react';
import {View, Text, TextInput} from 'react-native';
import type {QueueItem} from '@store/scanStore';
import {colors} from '@theme/index';
export function BatchWeights({items, weights, onChange}: {
  items: QueueItem[];
  weights: Record<string, string>;
  onChange: (weights: Record<string, string>) => void;
}) {
  return <View>
    <Text style={{color: colors.textPrimary}}>Peso individual de cada animal (kg)</Text>
    {items.filter(item => item.animalId).map(item => <View key={item.rfid}>
      <Text style={{color: colors.textPrimary}}>{item.rfid}</Text>
      <TextInput accessibilityLabel={'Peso de ' + item.rfid} keyboardType="decimal-pad"
        style={{color: colors.textPrimary, borderWidth: 1, borderColor: colors.border, padding: 12}}
        value={weights[item.animalId!] ?? ''}
        onChangeText={value => onChange({...weights, [item.animalId!]: value})}/>
    </View>)}
  </View>;
}
