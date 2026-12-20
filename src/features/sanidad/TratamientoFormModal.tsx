import {recordNativeFailure} from '@shared/utils/nativeFailure';
import {nativeUserMessage} from '@shared/utils/nativeUserMessage';
import {useServerState} from '@store/serverStateStore';
import {useCommandQueue} from '@store/commandQueueStore';
import {AnimalRepository} from '@data/repositories/AnimalRepository';
import {parseDecimal} from '@shared/utils/numericInput';
import React, { useState, useEffect, useCallback, useMemo, useRef } from 'react';
import {
  View,
  Text,
  StyleSheet,
  TextInput,
  ScrollView,
  Alert,
  TouchableOpacity,
} from 'react-native';
import { BottomSheetModal, BottomSheetScrollView } from '@gorhom/bottom-sheet';
import { useDatabase } from '@shared/hooks/useDatabase';
import { useHapticFeedback } from '@shared/hooks/useHapticFeedback';
import { Button } from '@shared/components/Button';
import { colors, spacing, typography } from '@theme/index';
import { SanidadRepository } from '@data/repositories/SanidadRepository';
import type { OperationCatalogModel } from '@data/models/OperationCatalogModel';
import type AnimalModel from '@data/models/AnimalModel';

interface Props {
  initialRfid?: string;
  visible: boolean;
  onClose: () => void;
}

export function TratamientoFormModal({ visible, onClose, initialRfid }: Props) {
  const bottomSheetRef = useRef<BottomSheetModal>(null);
  const snapPoints = useMemo(() => ['75%', '95%'], []);

  const database = useDatabase();
  const { triggerSuccess } = useHapticFeedback();

  const [rfid, setRfid] = useState('');
  const [animal, setAnimal] = useState<AnimalModel | null>(null);
  const snapshot=useServerState();
  const [batchId,setBatchId]=useState<string | null>(null);
  const [operations, setOperations] = useState<OperationCatalogModel[]>([]);
  const [selectedOpId, setSelectedOpId] = useState<string | null>(null);
  const [dosis, setDosis] = useState('');
  const [responsable, setResponsable] = useState('');
  const [notas, setNotas] = useState('');
  const [saving, setSaving] = useState(false);

  useEffect(() => {
    if (visible) {
      bottomSheetRef.current?.present();
      setRfid(initialRfid??'');
      setAnimal(null);
      setSelectedOpId(null);
      setDosis('');
      setResponsable('');
      setNotas('');

      void (async () => {
        try {
          const repo = new SanidadRepository(database);
          const ops = await repo.queryOperations().fetch();
          setOperations(ops);
          if(initialRfid){setAnimal(await new AnimalRepository(database).findByRfid(initialRfid));}
        } catch (e) {
          recordNativeFailure(e, 'TratamientoFormModal.load');
        }
      })();
    } else {
      bottomSheetRef.current?.dismiss();
    }
  }, [visible, database, initialRfid]);

  const lookupAnimal = useCallback(async () => {
    setAnimal(null);
    if (!rfid.trim()) return;
    try {
      const found = await new AnimalRepository(database).findByRfid(rfid.trim());
      if (found) {
        setAnimal(found);
      } else {
        Alert.alert('No encontrado', `No hay animal con caravana ${rfid.trim()}`);
        setAnimal(null);
      }
    } catch (e) {
      recordNativeFailure(e, 'TratamientoFormModal.load');
    }
  }, [rfid, database]);

  const supply=snapshot.healthSupplies.find(row=>row.operationId===selectedOpId);
  const batches=snapshot.batches.filter(row=>row.supplyId===supply?.id);
  const handleSave = useCallback(async () => {
    if (!animal) {
      Alert.alert('Error', 'Buscá un animal primero');
      return;
    }
    if (!selectedOpId) {
      Alert.alert('Error', 'Seleccioná una operación');
      return;
    }
    if (dosis.trim() && (parseDecimal(dosis) == null || (parseDecimal(dosis) ?? 0) <= 0)) {
      Alert.alert('Revisá la dosis', 'Ingresá una cantidad positiva.'); return;
    }
    if (supply && !batchId) {Alert.alert('Seleccioná la partida','Elegí la partida del producto que aplicaste.');return;}
    setSaving(true);
    try {
      await useCommandQueue.getState().enqueue('health.apply', {
        animal_id: animal.id, alcance:'animal', operation_id:selectedOpId,
        fecha:Date.now(), dosis:parseDecimal(dosis) ?? 1, responsable:responsable.trim(),
        insumo_id:supply?.id??null,partida_id:batchId,notas:notas.trim(),
      });
      triggerSuccess();
      onClose();
    } catch (error) {
      Alert.alert('Revisá la operación', nativeUserMessage(error, 'TratamientoFormModal.save', 'No se pudo registrar el tratamiento.'));
    } finally {
      setSaving(false);
    }
  }, [animal, selectedOpId, dosis, responsable, notas, database, triggerSuccess, onClose, supply, batchId]);

  const selectedOp = operations.find((o) => o.id === selectedOpId);

  return (
    <BottomSheetModal
      ref={bottomSheetRef}
      index={0}
      snapPoints={snapPoints}
      backgroundStyle={styles.sheet}
      handleIndicatorStyle={styles.indicator}
      onDismiss={onClose}
      enablePanDownToClose
    >
      <BottomSheetScrollView contentContainerStyle={styles.content}>
        <Text style={styles.title}>Registrar Tratamiento</Text>
        <Text style={{color:colors.textSecondary}}>La aplicación queda pendiente hasta confirmar producto, dosis y destinatarios en el servidor.</Text>

        <Text style={styles.fieldLabel}>CARAVANA ANIMAL</Text>
        <View style={styles.rfidRow}>
          <TextInput
            style={[styles.input, { flex: 1 }]}
            placeholder="Ej: ARG001234"
            placeholderTextColor={colors.textDisabled}
            value={rfid}
            onChangeText={text => {setRfid(text);setAnimal(null);}}
            autoCapitalize="characters"
            returnKeyType="search"
            onSubmitEditing={lookupAnimal}
          />
          <TouchableOpacity style={styles.searchBtn} onPress={lookupAnimal}>
            <Text style={styles.searchBtnText}>Buscar</Text>
          </TouchableOpacity>
        </View>

        {animal && (
          <View style={styles.animalFound}>
            <Text style={styles.animalFoundText}>✓ {animal.idCaravana}</Text>
            <Text style={styles.animalFoundSub}>{animal.categoria} · {animal.sexo === 'M' ? 'Macho' : 'Hembra'}</Text>
          </View>
        )}

        <Text style={styles.fieldLabel}>OPERACIÓN / MEDICAMENTO</Text>
        {operations.length === 0 ? (
          <Text style={styles.noMeds}>Sin operaciones en catálogo. Agregá desde Sanidad.</Text>
        ) : (
          <ScrollView horizontal showsHorizontalScrollIndicator={false} style={styles.chipsScroll}>
            <View style={styles.chips}>
              {operations.map((op) => (
                <TouchableOpacity
                  key={op.id}
                  style={[styles.chip, selectedOpId === op.id && styles.chipActive]}
                  onPress={() => {setSelectedOpId(op.id);setBatchId(null);}}
                >
                  <Text style={[styles.chipText, selectedOpId === op.id && styles.chipTextActive]}>
                    {op.nombre}
                  </Text>
                  {op.diasCarencia > 0 && (
                    <Text style={styles.chipSub}>{op.diasCarencia}d carencia</Text>
                  )}
                </TouchableOpacity>
              ))}
            </View>
          </ScrollView>
        )}

        {selectedOp && (
          <View style={styles.medInfo}>
            <Text style={styles.medInfoText}>
              Carencia: {selectedOp.diasCarencia} días
            </Text>
          </View>
        )}

                {supply&&<View>
          <Text style={styles.fieldLabel}>PARTIDA · {supply.unit}</Text>
          {batches.map(batch=><TouchableOpacity key={batch.id} onPress={()=>setBatchId(batch.id)}>
            <Text style={{color:batch.id===batchId?colors.primary:colors.textPrimary,padding:10}}>{batch.name} · {batch.quantity} {supply.unit} · vence {batch.expiresAt?new Date(batch.expiresAt).toLocaleDateString('es-AR'):'Sin fecha declarada'}</Text>
          </TouchableOpacity>)}
        </View>}
        <Text style={styles.fieldLabel}>DOSIS APLICADA</Text>
        <TextInput
          style={styles.input}
          placeholder="Ej: 5"
          placeholderTextColor={colors.textDisabled}
          value={dosis}
          onChangeText={setDosis}
        />

        <Text style={styles.fieldLabel}>RESPONSABLE</Text>
        <TextInput
          style={styles.input}
          placeholder="Nombre del veterinario"
          placeholderTextColor={colors.textDisabled}
          value={responsable}
          onChangeText={setResponsable}
        />

        <Text style={styles.fieldLabel}>NOTAS (opcional)</Text>
        <TextInput
          style={[styles.input, styles.inputMultiline]}
          placeholder="Observaciones..."
          placeholderTextColor={colors.textDisabled}
          multiline
          textAlignVertical="top"
          value={notas}
          onChangeText={setNotas}
        />

        <Button
          label="REGISTRAR TRATAMIENTO"
          onPress={handleSave}
          size="lg"
          disabled={!animal || !selectedOpId}
          loading={saving}
          style={styles.saveButton}
        />
      </BottomSheetScrollView>
    </BottomSheetModal>
  );
}

const styles = StyleSheet.create({
  sheet: { backgroundColor: colors.surfaceElevated },
  indicator: { backgroundColor: colors.border, width: 40 },
  content: { padding: spacing.lg, paddingBottom: spacing.xxl, gap: spacing.sm },
  title: {
    color: colors.textPrimary,
    fontSize: typography.sizes.xl,
    fontWeight: typography.weights.bold,
    marginBottom: spacing.sm,
  },
  fieldLabel: {
    color: colors.textSecondary,
    fontSize: typography.sizes.xs,
    fontWeight: typography.weights.bold,
    letterSpacing: 1.5,
    textTransform: 'uppercase',
    marginTop: spacing.sm,
  },
  input: {
    backgroundColor: colors.surface,
    borderRadius: 12,
    borderWidth: 1,
    borderColor: colors.border,
    color: colors.textPrimary,
    fontSize: typography.sizes.md,
    paddingHorizontal: spacing.md,
    height: spacing.touchTarget,
  },
  inputMultiline: { height: 80, paddingTop: spacing.sm },
  rfidRow: { flexDirection: 'row', gap: spacing.sm, alignItems: 'center' },
  searchBtn: {
    backgroundColor: colors.primary,
    borderRadius: 12,
    paddingHorizontal: spacing.md,
    height: spacing.touchTarget,
    justifyContent: 'center',
  },
  searchBtnText: {
    color: colors.background,
    fontWeight: typography.weights.bold,
    fontSize: typography.sizes.sm,
  },
  animalFound: {
    backgroundColor: 'rgba(0,214,143,0.12)',
    borderRadius: 12,
    padding: spacing.md,
    borderWidth: 1,
    borderColor: colors.primary,
  },
  animalFoundText: {
    color: colors.primary,
    fontSize: typography.sizes.md,
    fontWeight: typography.weights.bold,
  },
  animalFoundSub: {
    color: colors.textSecondary,
    fontSize: typography.sizes.sm,
    marginTop: 2,
  },
  noMeds: { color: colors.textDisabled, fontSize: typography.sizes.sm, fontStyle: 'italic' },
  chipsScroll: { marginTop: spacing.xs },
  chips: { flexDirection: 'row', gap: spacing.xs },
  chip: {
    paddingHorizontal: spacing.md,
    paddingVertical: spacing.sm,
    borderRadius: 12,
    borderWidth: 1,
    borderColor: colors.border,
    backgroundColor: colors.surface,
    minWidth: 100,
  },
  chipActive: { borderColor: colors.warning, backgroundColor: 'rgba(255,170,0,0.12)' },
  chipText: { color: colors.textSecondary, fontSize: typography.sizes.sm, fontWeight: typography.weights.medium },
  chipTextActive: { color: colors.warning, fontWeight: typography.weights.bold },
  chipSub: { color: colors.textDisabled, fontSize: typography.sizes.xs, marginTop: 2 },
  medInfo: {
    backgroundColor: colors.surface,
    borderRadius: 12,
    padding: spacing.md,
    gap: 4,
  },
  medInfoText: { color: colors.textSecondary, fontSize: typography.sizes.sm },
  saveButton: { marginTop: spacing.lg },
});
