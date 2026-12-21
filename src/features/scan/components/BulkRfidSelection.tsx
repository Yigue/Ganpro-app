import React from 'react';
import {View, Text, TouchableOpacity} from 'react-native';
import {BottomSheetFlatList} from '@gorhom/bottom-sheet';
import type {QueueItem} from '@store/scanStore';
import {styles} from './bulkRegistrationStyles';
interface Props {
  unknownItems: QueueItem[];
  selectedRfids: Set<string>;
  onToggle: (rfid: string) => void;
  onSelectAll: () => void;
  onContinue: () => void;
}
function RfidRow({
  item,
  selected,
  onToggle,
}: {
  item: QueueItem;
  selected: boolean;
  onToggle: (rfid: string) => void;
}) {
  return (
    <TouchableOpacity
      style={[styles.rfidRow, selected && styles.rfidRowSelected]}
      onPress={() => onToggle(item.rfid)}
      activeOpacity={0.8}
      accessibilityRole="checkbox"
      accessibilityState={{ checked: selected }}
    >
      <View style={[styles.checkbox, selected && styles.checkboxSelected]}>
        {selected && <Text style={styles.checkmark}>✓</Text>}
      </View>
      <Text style={styles.rfidText} numberOfLines={1}>{item.rfid}</Text>
      <View style={styles.newBadge}>
        <Text style={styles.newBadgeText}>NUEVO</Text>
      </View>
    </TouchableOpacity>
  );
}

export function BulkRfidSelection({unknownItems, selectedRfids, onToggle, onSelectAll, onContinue}: Props) {
  return (
    <View style={styles.content}>
      <View style={styles.headerRow}>
        <Text style={styles.title}>Animales Nuevos</Text>
        <View style={styles.countBadge}>
          <Text style={styles.countText}>{unknownItems.length}</Text>
        </View>
      </View>
      <Text style={styles.subtitle}>
        Seleccioná los RFIDs que quierés registrar juntos con la misma categoría.
      </Text>

      <View style={styles.selectionRow}>
        <TouchableOpacity onPress={onSelectAll} activeOpacity={0.8}>
          <Text style={styles.selectAllText}>
            {selectedRfids.size === unknownItems.length ? 'Deseleccionar todos' : 'Seleccionar todos'}
          </Text>
        </TouchableOpacity>
        <Text style={styles.selectionCount}>
          {selectedRfids.size} de {unknownItems.length}
        </Text>
      </View>

      <BottomSheetFlatList
        data={unknownItems}
        keyExtractor={item => item.rfid}
        renderItem={({ item }) => (
          <RfidRow
            item={item}
            selected={selectedRfids.has(item.rfid)}
            onToggle={onToggle}
          />
        )}
        contentContainerStyle={styles.listContent}
        style={styles.list}
      />

      <TouchableOpacity
        style={[styles.continueBtn, selectedRfids.size === 0 && styles.btnDisabled]}
        onPress={onContinue}
        disabled={selectedRfids.size === 0}
        activeOpacity={0.8}
        accessibilityRole="button"
      >
        <Text style={styles.continueBtnText}>
          CONTINUAR CON {selectedRfids.size} SELECCIONADOS →
        </Text>
      </TouchableOpacity>
    </View>
  );
}
