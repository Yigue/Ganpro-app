import React, {useEffect, useMemo, useRef} from 'react';
import {View, Text, TextInput, ScrollView, TouchableOpacity} from 'react-native';
import {BottomSheetModal, BottomSheetScrollView} from '@gorhom/bottom-sheet';
import {Button} from '@shared/components/Button';
import {colors, typography} from '@theme/index';
import {CATEGORIA_MOVIMIENTO} from '@core/constants/sanidad';
import {useFinancialDocument} from '../hooks/useFinancialDocument';
import {sheetStyles} from './financialSheetStyles';
const CATEGORIA_META: Record<string, { icon: string; color: string }> = {
  SANIDAD: { icon: '💉', color: colors.warning },
  NUTRICION: { icon: '🌾', color: colors.primary },
  ALQUILER: { icon: '🏡', color: colors.info },
  VENTA: { icon: '💰', color: colors.primary },
  COMPRA: { icon: '🛒', color: '#C35BD0' },
  OTRO: { icon: '📋', color: colors.textSecondary },
};

export function GastoFormModal({visible, onClose}: {visible: boolean; onClose: () => void}) {
  const bottomSheetRef = useRef<BottomSheetModal>(null);
  const snapPoints = useMemo(() => ['75%', '95%'], []);
  const form = useFinancialDocument(visible, onClose);
  const {tipo, categoria, monto, descripcion, counterparty, dteNumero, saving, handleSave,
    setTipo, setCategoria, setMonto, setDescripcion, setCounterparty, setDteNumero} = form;
  useEffect(() => {
    if (visible) bottomSheetRef.current?.present(); else bottomSheetRef.current?.dismiss();
  }, [visible]);
  return (
    <BottomSheetModal
      ref={bottomSheetRef}
      index={0}
      snapPoints={snapPoints}
      enableDynamicSizing={false}
      backgroundStyle={sheetStyles.sheet}
      handleIndicatorStyle={sheetStyles.indicator}
      onDismiss={onClose}
      enablePanDownToClose={!saving}
      enableDismissOnClose={!saving}
    >
      <BottomSheetScrollView contentContainerStyle={sheetStyles.content} keyboardShouldPersistTaps="handled">
        <Text style={sheetStyles.title}>Registrar comprobante</Text>
        <Text style={{color: colors.textSecondary}}>Pendiente de confirmación. Registrar el comprobante no registra un cobro o pago.</Text>
        {!form.authorized && <Text style={{color: colors.warning}}>Autorizá el teléfono y sincronizá desde Ajustes.</Text>}
        <View pointerEvents={saving ? 'none' : 'auto'}>

        <Text style={sheetStyles.fieldLabel}>TIPO</Text>
        <View style={sheetStyles.toggleRow}>
          {(['GASTO', 'INGRESO'] as const).map((t) => (
            <TouchableOpacity
              key={t}
              style={[
                sheetStyles.toggleBtn,
                tipo === t && (t === 'GASTO' ? sheetStyles.toggleGastoActive : sheetStyles.toggleIngresoActive),
              ]}
              onPress={() => setTipo(t)}
            >
              <Text style={[sheetStyles.toggleText, tipo === t && sheetStyles.toggleTextActive]}>
                {t === 'GASTO' ? '📤 Gasto' : '📥 Ingreso'}
              </Text>
            </TouchableOpacity>
          ))}
        </View>

        <Text style={sheetStyles.fieldLabel}>CATEGORÍA</Text>
        <ScrollView horizontal showsHorizontalScrollIndicator={false}>
          <View style={sheetStyles.chips}>
            {Object.keys(CATEGORIA_MOVIMIENTO).filter(cat=>!['VENTA','COMPRA'].includes(cat)).map((cat) => {
              const meta = CATEGORIA_META[cat];
              return (
                <TouchableOpacity
                  key={cat}
                  style={[
                    sheetStyles.chip,
                    categoria === cat && { borderColor: meta.color, backgroundColor: `${meta.color}20` },
                  ]}
                  onPress={() => setCategoria(cat)}
                >
                  <Text style={sheetStyles.chipIcon}>{meta.icon}</Text>
                  <Text
                    style={[
                      sheetStyles.chipText,
                      categoria === cat && { color: meta.color, fontWeight: typography.weights.bold },
                    ]}
                  >
                    {cat}
                  </Text>
                </TouchableOpacity>
              );
            })}
          </View>
        </ScrollView>

        <Text style={sheetStyles.fieldLabel}>MONTO (ARS) *</Text>
        <Text style={{color: colors.textSecondary}}>Hasta dos decimales, con coma o punto.</Text>
        <TextInput
          style={sheetStyles.input}
          placeholder="0"
          placeholderTextColor={colors.textDisabled}
          keyboardType="numeric"
          value={monto}
          onChangeText={setMonto}
        />

        <Text style={sheetStyles.fieldLabel}>CLIENTE / PROVEEDOR *</Text>
        <TextInput accessibilityLabel="Cliente / proveedor" style={sheetStyles.input} value={counterparty} onChangeText={setCounterparty} maxLength={200}/>
        <Text style={sheetStyles.fieldLabel}>DESCRIPCIÓN</Text>
        <TextInput
          style={sheetStyles.input}
          placeholder="Ej: Ivermectina para lote norte"
          placeholderTextColor={colors.textDisabled}
          value={descripcion}
          onChangeText={setDescripcion}
          maxLength={2000}
        />

        <Text style={sheetStyles.fieldLabel}>N° DTe / DTA (opcional)</Text>
        <TextInput
          style={sheetStyles.input}
          placeholder="Ej: DTA-2025-001"
          placeholderTextColor={colors.textDisabled}
          value={dteNumero}
          onChangeText={setDteNumero}
          maxLength={120}
        />

        </View>
        <Button
          label="GUARDAR"
          onPress={handleSave}
          size="lg"
          disabled={!form.canSave}
          loading={saving}
          style={sheetStyles.saveButton}
        />
      </BottomSheetScrollView>
    </BottomSheetModal>
  );
}

