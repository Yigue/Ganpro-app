import React, { useCallback, useEffect, useRef, useState } from 'react';
import {
  View,
  TextInput,
  StyleSheet,
  Text,
  TouchableOpacity,
  Animated,
} from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import {useSettingsStore} from '@store/settingsStore';
import {useIsFocused} from '@react-navigation/native';
import type { BottomSheetModal } from '@gorhom/bottom-sheet';
import { useScanRecovery,useScanStore } from '@store/scanStore';
import { useSyncStore } from '@store/syncStore';
import { useRFIDScanner } from './hooks/useRFIDScanner';
import { AnimalRegistrationModal } from './AnimalRegistrationModal';
import { EventActionSheet } from './EventActionSheet';
import { BatchActionSheet } from './BatchActionSheet';
import { BulkRegistrationSheet } from './BulkRegistrationSheet';
import {
  SegmentedControl,
  IndividualModeView,
  BatchModeView,
  SessionQueueView,
  ItemDetailModal,
} from './components';
import { type QueueItem } from '@store/scanStore';
import { colors, spacing, typography } from '@theme/index';

/**
 * Show the mock scan button in dev builds AND in any build where the
 * EXPO_PUBLIC_ENABLE_MOCK_BUTTON env variable is set to "true".
 * Set this variable in eas.json under the "preview" profile (or any staging profile)
 * to surface the button outside the Expo dev client:
 *
 *   "preview": { "env": { "EXPO_PUBLIC_ENABLE_MOCK_BUTTON": "true" } }
 */
const SHOW_MOCK_BUTTON =
  __DEV__ || process.env.EXPO_PUBLIC_ENABLE_MOCK_BUTTON === 'true';

export function ScanScreen() {
  const recovery=useScanRecovery();
  const currentRfid = useScanStore(s => s.currentRfid);
  const phase = useScanStore(s => s.phase);
  const scanError = useScanStore(s => s.scanError);
  const isRegistrationModalOpen = useScanStore(s => s.isRegistrationModalOpen);
  const isEventSheetOpen = useScanStore(s => s.isEventSheetOpen);
  const closeRegistrationModal = useScanStore(s => s.closeRegistrationModal);
  const closeEventSheet = useScanStore(s => s.closeEventSheet);
  const reset = useScanStore(s => s.reset);
  const batchMode = useScanStore(s => s.batchMode);
  const queue = useScanStore(s => s.queue);
  const isBatchSheetOpen = useScanStore(s => s.isBatchSheetOpen);
  const toggleBatchMode = useScanStore(s => s.toggleBatchMode);
  const openBatchSheet = useScanStore(s => s.openBatchSheet);
  const closeBatchSheet = useScanStore(s => s.closeBatchSheet);
  const clearQueue = useScanStore(s => s.clearQueue);
  const sessionActive = useScanStore(s => s.sessionActive);
  const hardwareMode = useScanStore(s => s.hardwareMode);
  const startSession = useScanStore(s => s.startSession);
  const endSession = useScanStore(s => s.endSession);
  const setHardwareMode = useScanStore(s => s.setHardwareMode);
  const isBulkRegistrationOpen = useScanStore(s => s.isBulkRegistrationOpen);
  const openBulkRegistration = useScanStore(s => s.openBulkRegistration);
  const closeBulkRegistration = useScanStore(s => s.closeBulkRegistration);
  const isOnline = useSyncStore(s => s.isOnline);
  const hasServer = useSettingsStore(s => Boolean(s.syncApiUrl));
  const syncStatus = useSyncStore(s => s.status);

  const [selectedQueueItem, setSelectedQueueItem] = useState<QueueItem | null>(null);
  const itemDetailModalRef = useRef<BottomSheetModal>(null);
  const isFocused = useIsFocused();
  const readerEnabled = isFocused && recovery.ready && (!batchMode || sessionActive) && !selectedQueueItem &&
    !isRegistrationModalOpen && !isEventSheetOpen && !isBatchSheetOpen && !isBulkRegistrationOpen;
  const {inputRef, ensureFocus, onBlur, onFocus, isReady, onSubmitEditing, injectMock} =
    useRFIDScanner(readerEnabled);

  // Drive the ItemDetailModal via ref instead of visible prop
  useEffect(() => {
    if (selectedQueueItem != null) {
      itemDetailModalRef.current?.present();
    } else {
      itemDetailModalRef.current?.dismiss();
    }
  }, [selectedQueueItem]);

  const flashAnim = useRef(new Animated.Value(0)).current;

  // Full-screen flash overlay on scan result
  useEffect(() => {
    if (phase === 'found' || phase === 'not_found' || phase === 'error') {
      Animated.sequence([
        Animated.timing(flashAnim, { toValue: 1, duration: 80, useNativeDriver: true }),
        Animated.timing(flashAnim, { toValue: 0, duration: 500, useNativeDriver: true }),
      ]).start();
    }
  }, [phase, flashAnim]);

  const flashBg =
    phase === 'found'
      ? colors.scanSuccess
      : phase === 'not_found' || phase === 'error'
        ? colors.scanError
        : 'transparent';

  const handleManualRefocus = useCallback(() => {
    reset();
    ensureFocus();
  }, [reset, ensureFocus]);

  const handleModeChange = useCallback(
    (index: 0 | 1) => {
      if ((index === 0) === !batchMode) return; // no change
      toggleBatchMode();
      ensureFocus();
    },
    [batchMode, toggleBatchMode, ensureFocus]
  );

  const handleHardwareModeChange = useCallback(
    (index: 0 | 1) => {
      setHardwareMode(index === 0 ? 'single' : 'continuous');
      ensureFocus();
    },
    [setHardwareMode, ensureFocus]
  );

  const handleStartSession = useCallback(() => {
    startSession();
    ensureFocus();
  }, [startSession, ensureFocus]);

  const handleEndSession = useCallback(() => {
    endSession();
    ensureFocus();
  }, [endSession, ensureFocus]);

  const handleItemPress = useCallback((item: QueueItem) => {
    setSelectedQueueItem(item);
  }, []);

  const handleItemProcessed = useCallback(() => {
    setSelectedQueueItem(null);
    ensureFocus();
  }, [ensureFocus]);

  const handleCloseItemModal = useCallback(() => {
    setSelectedQueueItem(null);
    ensureFocus();
  }, [ensureFocus]);

  if(!recovery.ready)return <SafeAreaView style={{flex:1,padding:24,backgroundColor:colors.background}}><Text style={{color:colors.textPrimary}}>{recovery.failed?'Las lecturas guardadas requieren recuperación. Abrí Ajustes para conservar una copia antes de continuar.':'Recuperando las lecturas guardadas…'}</Text></SafeAreaView>;
  return (
    <SafeAreaView style={styles.container} edges={['top', 'bottom']}>

      {/*
       * ── Invisible RFID Capture Input ──────────────────────────────────────
       * This is the core of HID keyboard capture. Visually hidden (height: 1,
       * opacity: 0) but remains in layout so it can receive focus.
       * showSoftInputOnFocus={false} prevents the soft keyboard from appearing.
       * blurOnSubmit={false} keeps focus after Enter for immediate next scan.
       *
       * CRITICAL: Do NOT move or conditionally render this input. It MUST stay
       * unconditionally in ScanScreen at the root level to ensure HID events
       * are captured only while this screen owns focus and no form is open.
       */}
      <TextInput
        ref={inputRef}
        style={styles.hiddenInput}
        editable={Boolean(readerEnabled)}
        showSoftInputOnFocus={false}
        autoCorrect={false}
        autoCapitalize="none"
        keyboardType="default"
        returnKeyType="done"
        onSubmitEditing={onSubmitEditing}
        onBlur={onBlur}
        onFocus={onFocus}
        blurOnSubmit={false}
        testID="rfid-input"
        accessible={false}
      />

      {/* Flash overlay */}
      <Animated.View
        style={[
          StyleSheet.absoluteFillObject,
          { backgroundColor: flashBg, opacity: flashAnim },
        ]}
        pointerEvents="none"
      />

      {/* Top status bar */}
      <View style={styles.statusBar}>
        <View style={[styles.dot, { backgroundColor: isOnline ? colors.success : colors.error }]} />
        <Text style={styles.statusText}>
          {!hasServer ? 'Guardado local · Servidor sin configurar' : isOnline ? 'Red disponible' : 'Sin conexión'}
          {syncStatus === 'syncing' ? ' · Sincronizando...' : ''}
          {syncStatus === 'success' ? ' · Sincronizado ✓' : ''}
        </Text>
      </View>

      {scanError && <Text accessibilityRole="alert" accessibilityLiveRegion="polite" style={{color: colors.error, paddingHorizontal: spacing.md}}>{scanError}</Text>}

      <Text accessibilityLiveRegion="polite" style={{color: isReady ? colors.success : colors.textSecondary, paddingHorizontal: spacing.md}}>
        {readerEnabled ? isReady ? 'Lector listo' : 'Activando lector · tocá para activar si el foco automático está deshabilitado' : 'Lector en pausa'}
      </Text>
      {/* Mode toggle */}
      <View style={styles.segmentedWrapper}>
        <SegmentedControl
          options={['Individual', 'Lote']}
          selectedIndex={batchMode ? 1 : 0}
          onChange={handleModeChange}
          style={styles.segmentedControl}
        />
      </View>

      {sessionActive && (
        <View style={styles.segmentedWrapper}>
          <SegmentedControl
            options={['Simple', 'Continuo']}
            selectedIndex={hardwareMode === 'single' ? 0 : 1}
            onChange={handleHardwareModeChange}
            style={styles.segmentedControl}
          />
        </View>
      )}

      {/* Dev/staging mock button — absent in production */}
      {SHOW_MOCK_BUTTON && (
        <TouchableOpacity
          style={styles.mockBtn}
          onPress={() => injectMock()}
          activeOpacity={0.8}
          accessibilityLabel="Simular Escaneo"
          accessibilityRole="button"
        >
          <Text style={styles.mockBtnText}>Simular Escaneo</Text>
        </TouchableOpacity>
      )}

      {batchMode && !sessionActive && (
        <TouchableOpacity
          style={styles.startSessionBtn}
          onPress={handleStartSession}
          activeOpacity={0.8}
          accessibilityRole="button"
        >
          <Text style={styles.startSessionBtnText}>INICIAR TRABAJO EN MANGA</Text>
        </TouchableOpacity>
      )}

      {batchMode && sessionActive && (
        <TouchableOpacity
          style={styles.endSessionBtn}
          onPress={handleEndSession}
          activeOpacity={0.8}
          accessibilityRole="button"
        >
          <Text style={styles.endSessionBtnText}>FINALIZAR SESIÓN</Text>
        </TouchableOpacity>
      )}

      {/* Center content — delegated to mode sub-components */}
      <View style={styles.centerContent}>
        {batchMode && sessionActive ? (
          <SessionQueueView
            queue={queue}
            onClear={clearQueue}
            onProcess={openBatchSheet}
            onBulkRegister={openBulkRegistration}
            onItemPress={handleItemPress}
            ensureFocus={ensureFocus}
          />
        ) : batchMode ? (
          <BatchModeView
            queue={queue}
            onClear={clearQueue}
            onProcess={openBatchSheet}
            ensureFocus={ensureFocus}
          />
        ) : (
          <IndividualModeView phase={phase} currentRfid={currentRfid} />
        )}
      </View>

      {/* Explicit activation is also available for a session with automatic focus disabled. */}
      {(!batchMode || sessionActive) && (
        <TouchableOpacity
          style={styles.refocusButton}
          onPress={handleManualRefocus}
          activeOpacity={0.8}
          accessibilityLabel="Activar escáner"
          accessibilityRole="button"
        >
          <Text style={styles.refocusButtonText}>
            {batchMode ? 'ACTIVAR LECTOR' : phase === 'idle' ? 'TAP PARA ESCANEAR' : 'NUEVO ESCANEO'}
          </Text>
        </TouchableOpacity>
      )}

      {/* Modals */}
      <AnimalRegistrationModal
        visible={isRegistrationModalOpen}
        rfid={currentRfid ?? ''}
        onClose={closeRegistrationModal}
        onSaved={() => {
          closeRegistrationModal();
          ensureFocus();
        }}
      />

      <EventActionSheet
        visible={isEventSheetOpen}
        rfid={currentRfid ?? ''}
        onClose={() => {
          closeEventSheet();
          ensureFocus();
        }}
      />

      <BatchActionSheet
        visible={isBatchSheetOpen}
        onClose={() => {
          closeBatchSheet();
          ensureFocus();
        }}
      />

      <ItemDetailModal
        item={selectedQueueItem}
        bottomSheetRef={itemDetailModalRef}
        onClose={handleCloseItemModal}
        onProcessed={handleItemProcessed}
      />

      <BulkRegistrationSheet
        visible={isBulkRegistrationOpen}
        unknownItems={queue.filter(i => i.status === 'pending_registration')}
        onClose={() => {
          closeBulkRegistration();
          ensureFocus();
        }}
      />
    </SafeAreaView>
  );
}

const styles = StyleSheet.create({
  container: {
    flex: 1,
    backgroundColor: colors.background,
  },
  hiddenInput: {
    position: 'absolute',
    opacity: 0,
    height: 1,
    width: 1,
    top: 0,
    left: 0,
  },
  statusBar: {
    flexDirection: 'row',
    alignItems: 'center',
    paddingHorizontal: spacing.md,
    paddingVertical: spacing.sm,
    gap: spacing.xs,
  },
  dot: {
    width: 8,
    height: 8,
    borderRadius: 4,
  },
  statusText: {
    color: colors.textSecondary,
    fontSize: typography.sizes.sm,
    flex: 1,
  },
  segmentedWrapper: {
    paddingHorizontal: spacing.md,
    paddingBottom: spacing.sm,
  },
  segmentedControl: {
    alignSelf: 'center',
    width: 240,
  },
  mockBtn: {
    marginHorizontal: spacing.md,
    marginBottom: spacing.xs,
    backgroundColor: colors.warningAlpha,
    borderRadius: 10,
    borderWidth: 1,
    borderColor: colors.warning,
    height: 40,
    alignItems: 'center',
    justifyContent: 'center',
  },
  mockBtnText: {
    color: colors.warning,
    fontSize: typography.sizes.sm,
    fontWeight: typography.weights.semibold,
    letterSpacing: 0.5,
  },
  centerContent: {
    flex: 1,
    alignItems: 'center',
    justifyContent: 'center',
    paddingHorizontal: spacing.lg,
    gap: spacing.md,
  },
  refocusButton: {
    margin: spacing.md,
    backgroundColor: colors.primary,
    borderRadius: 16,
    height: spacing.touchTargetLg,
    alignItems: 'center',
    justifyContent: 'center',
  },
  refocusButtonText: {
    color: colors.textOnPrimary,
    fontSize: typography.sizes.md,
    fontWeight: typography.weights.heavy,
    letterSpacing: 2,
  },
  startSessionBtn: {
    margin: spacing.md,
    backgroundColor: colors.primary,
    borderRadius: 16,
    height: spacing.touchTargetLg,
    alignItems: 'center',
    justifyContent: 'center',
  },
  startSessionBtnText: {
    color: colors.textOnPrimary,
    fontSize: typography.sizes.md,
    fontWeight: typography.weights.heavy,
    letterSpacing: 1.5,
  },
  endSessionBtn: {
    marginHorizontal: spacing.md,
    marginBottom: spacing.sm,
    backgroundColor: 'transparent',
    borderRadius: 16,
    borderWidth: 1.5,
    borderColor: colors.error,
    height: 44,
    alignItems: 'center',
    justifyContent: 'center',
  },
  endSessionBtnText: {
    color: colors.error,
    fontSize: typography.sizes.sm,
    fontWeight: typography.weights.semibold,
    letterSpacing: 1,
  },
});
