import {AnimalDetail} from './model/AnimalDetail';
import {useSyncStore} from '@store/syncStore';
import React, { useState, useCallback } from 'react';
import { ObservableErrorBoundary } from '@shared/components/ObservableErrorBoundary';
import { InventoryContainer } from './model/InventoryContainer';
import type AnimalModel from '@data/models/AnimalModel';
import type { CategoriaType } from '@core/constants/categories';

/**
 * InventoryScreen — thin orchestration layer.
 * Manages only local UI state (filter, refreshing, selected animal).
 * All data concerns delegated to InventoryContainer (WatermelonDB).
 */
export function InventoryScreen() {
  const [filterCategory, setFilterCategory] = useState<CategoriaType | null>(null);
  const refreshing = useSyncStore(state => state.status === 'syncing');
  const [selected, setSelected] = useState<string | null>(null);

  const onRefresh = useCallback(() => {
    useSyncStore.getState().requestSync();
  }, []);

  const onAnimalPress = useCallback((animal: AnimalModel) => { setSelected(animal.id); }, []);

  return (
    <ObservableErrorBoundary fallbackTitle="Error al cargar inventario">
      {selected && <AnimalDetail id={selected} onClose={() => setSelected(null)}/>}
      <InventoryContainer
        filterCategory={filterCategory}
        onFilterChange={setFilterCategory}
        onAnimalPress={onAnimalPress}
        refreshing={refreshing}
        onRefresh={onRefresh}
      />
    </ObservableErrorBoundary>
  );
}
