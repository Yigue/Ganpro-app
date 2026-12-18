import {PendingCommands} from '@shared/components/PendingCommands';
import React, { useState, useCallback } from 'react';
import { ObservableErrorBoundary } from '@shared/components/ObservableErrorBoundary';
import {Button} from '@shared/components/Button';
import {TratamientoFormModal} from './TratamientoFormModal';
import { SanidadContainer } from './model/SanidadContainer';

/**
 * SanidadScreen — thin orchestration layer.
 * Manages only local UI state (refreshing, modal visibility).
 * All data concerns delegated to SanidadContainer (WatermelonDB).
 */
export function SanidadScreen() {
  const [treatmentOpen,setTreatmentOpen] = useState(false);
  const [refreshing, setRefreshing] = useState(false);

  const onRefresh = useCallback(() => {
    setRefreshing(true);
    setTimeout(() => setRefreshing(false), 1000);
  }, []);

  return (
    <ObservableErrorBoundary fallbackTitle="Error al cargar sanidad">
      <PendingCommands/>
      <Button label="Registrar aplicación sanitaria" onPress={() => setTreatmentOpen(true)}/>
      <TratamientoFormModal visible={treatmentOpen} onClose={() => setTreatmentOpen(false)}/>
      <SanidadContainer
        refreshing={refreshing}
        onRefresh={onRefresh}
      />
    </ObservableErrorBoundary>
  );
}
