import React, {useCallback, useState} from 'react';
import {useSyncStore} from '@store/syncStore';
import {PendingCommands} from '@shared/components/PendingCommands';
import {ObservableErrorBoundary} from '@shared/components/ObservableErrorBoundary';
import {FinancieroContainer} from './model/FinancieroContainer';
import {GastoFormModal} from './ui/GastoFormModal';
import {PrecioMercadoModal} from './ui/PrecioMercadoModal';
export function FinancieroScreen() {
  const [filterCategoria, setFilterCategoria] = useState<string | null>(null);
  const [showGastoModal, setShowGastoModal] = useState(false);
  const [showPrecioModal, setShowPrecioModal] = useState(false);
  const refreshing = useSyncStore(state=>state.status==='syncing');

  const onRefresh = useCallback(() => {
    useSyncStore.getState().requestSync();
  }, []);

  return (
    <ObservableErrorBoundary fallbackTitle="Error al cargar finanzas">
      <PendingCommands/>
      <FinancieroContainer
        filterCategoria={filterCategoria}
        onFilterChange={setFilterCategoria}
        onAdd={() => setShowGastoModal(true)}
        onEditPrecios={() => setShowPrecioModal(true)}
        refreshing={refreshing}
        onRefresh={onRefresh}
      />
      <GastoFormModal visible={showGastoModal} onClose={() => setShowGastoModal(false)} />
      <PrecioMercadoModal visible={showPrecioModal} onClose={() => setShowPrecioModal(false)} />
    </ObservableErrorBoundary>
  );
}
