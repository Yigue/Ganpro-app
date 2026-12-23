import {useEffect, useState} from 'react';
import {useDatabase} from '@shared/hooks/useDatabase';
import {SanidadRepository} from '@data/repositories/SanidadRepository';
import {nativeUserMessage} from '@shared/utils/nativeUserMessage';
import type {TreatmentOperation} from '../model/treatment';
export function useTreatmentCatalog(visible: boolean) {
  const database = useDatabase();
  const [operations, setOperations] = useState<TreatmentOperation[]>([]);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  useEffect(() => {
    let current = true;
    setOperations([]); setError(null); setLoading(visible);
    if (visible) void new SanidadRepository(database).queryOperations().fetch().then(rows => {
      if (current) setOperations(rows.map(row => ({id: row.id, nombre: row.nombre, diasCarencia: row.diasCarencia})));
    }).catch((cause: unknown) => {
      if (current) setError(nativeUserMessage(cause, 'health.catalog', 'No se pudo consultar el catálogo. Cerrá y reintentá.'));
    }).finally(() => {if (current) setLoading(false);});
    return () => {current = false;};
  }, [visible, database]);
  return {operations, loading, error};
}
