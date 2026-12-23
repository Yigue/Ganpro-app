import React from 'react';
import {View, Text, TouchableOpacity, ActivityIndicator} from 'react-native';
import {BottomSheetScrollView} from '@gorhom/bottom-sheet';
import {CATEGORIAS_MACHO, CATEGORIAS_HEMBRA, type CategoriaType} from '@core/constants/categories';
import type {RegistrationLot} from '../hooks/useRegistrationLots';
import {RegistrationLotPicker} from './RegistrationLotPicker';
import {colors} from '@theme/index';
import {styles} from './bulkRegistrationStyles';
interface Props {
  count: number;
  category: CategoriaType | null;
  lots: RegistrationLot[];
  error: string | null;
  lotId: string | null;
  saving: boolean;
  onBack: () => void;
  onCategory: (category: CategoriaType) => void;
  onLot: (id: string | null) => void;
  onRegister: () => void;
}
export function BulkAnimalData({count, category, lots, error, lotId, saving, onBack, onCategory, onLot, onRegister}: Props) {
  const isRegisterEnabled = category !== null && count > 0 && !saving;
  return (
    <BottomSheetScrollView>
      <View style={styles.content}>
              <TouchableOpacity
          style={styles.backBtn}
          onPress={onBack}
          activeOpacity={0.8}
        >
          <Text style={styles.backBtnText}>← Volver</Text>
        </TouchableOpacity>

        <View style={styles.headerRow}>
          <Text style={styles.title}>Datos del Lote</Text>
          <View style={styles.countBadge}>
            <Text style={styles.countText}>{count}</Text>
          </View>
        </View>
        <Text style={styles.subtitle}>
          Estos datos se aplicarán a los {count} RFIDs seleccionados.
        </Text>

        {/* Categoría */}
        <Text style={styles.sectionLabel}>CATEGORÍA</Text>
        <View style={styles.grid}>
          {[...CATEGORIAS_MACHO, ...CATEGORIAS_HEMBRA].map(cat => (
            <TouchableOpacity
              key={cat}
              style={[styles.chipOption, category === cat && styles.chipSelected]}
              onPress={() => onCategory(cat)}
              activeOpacity={0.8}
            >
              <Text style={[styles.chipText, category === cat && styles.chipTextSelected]}>
                {cat}
              </Text>
            </TouchableOpacity>
          ))}
        </View>

        <RegistrationLotPicker lots={lots} error={error} selected={lotId} onSelect={onLot}/>

        <TouchableOpacity
          style={[styles.registerBtn, !isRegisterEnabled && styles.btnDisabled]}
          onPress={onRegister}
          disabled={!isRegisterEnabled}
          activeOpacity={0.8}
          accessibilityRole="button"
        >
          {saving ? (
            <ActivityIndicator color={colors.textOnPrimary} />
          ) : (
            <Text style={styles.registerBtnText}>
              REGISTRAR {count} ANIMAL{count !== 1 ? 'ES' : ''}
            </Text>
          )}
        </TouchableOpacity>
      </View>
    </BottomSheetScrollView>
  );
}
