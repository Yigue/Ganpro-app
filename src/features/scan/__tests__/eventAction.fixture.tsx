import type React from 'react';

// ── Database mock ──────────────────────────────────────────────────────────────

const NOW = Date.now();
const DAY = 86_400_000;

export const mockAnimal = {
  id: 'animal-001',
  idCaravana: 'AR123456',
  loteId: 'lote-001',
  categoria: 'Vaca',
  sexo: 'H',
  estado: 'ACTIVO',
};

export const mockCarenciaActiva = {
  id: 'trat-001',
  animalId: 'animal-001',
  fechaFinCarencia: NOW + DAY * 5,
  medicamentoId: 'med-001',
};

export const mockFindByRfid = jest.fn();
export const mockGetCarenciaActivaDetalle = jest.fn();
export const mockUpdateCategoria = jest.fn();
export const mockCreate = jest.fn();
export const mockTransferToLote = jest.fn();
export const mockFetchLotes = jest.fn().mockResolvedValue([]);
export const mockFetchCount = jest.fn().mockResolvedValue(0);
export const mockWrite = jest.fn(async (fn: () => Promise<unknown>) => fn());

jest.mock('@data/repositories/AnimalRepository', () => ({
  AnimalRepository: jest.fn().mockImplementation(() => ({
    findByRfid: mockFindByRfid,
    transferToLote: mockTransferToLote,
    updateCategoria: mockUpdateCategoria,
  })),
}));

jest.mock('@data/repositories/EventoRepository', () => ({
  EventoRepository: jest.fn().mockImplementation(() => ({
    create: mockCreate,
  })),
}));

jest.mock('@data/repositories/SanidadRepository', () => ({
  SanidadRepository: jest.fn().mockImplementation(() => ({
    getCarenciaActivaDetalle: mockGetCarenciaActivaDetalle,
  })),
}));

export const mockDatabase = {
  get: jest.fn().mockReturnValue({
    query: jest.fn().mockReturnValue({fetch: mockFetchLotes, fetchCount: mockFetchCount}),
    find: jest.fn().mockResolvedValue({update: jest.fn(), hectareas: 10}),
  }),
  write: mockWrite,
};
jest.mock('@shared/hooks/useDatabase', () => ({useDatabase: () => mockDatabase}));

jest.mock('@shared/hooks/useHapticFeedback', () => ({
  useHapticFeedback: () => ({
    triggerSelection: jest.fn(),
    triggerSuccess: jest.fn(),
    triggerHeavy: jest.fn(),
    triggerError: jest.fn(),
  }),
}));

jest.mock('@gorhom/bottom-sheet', () => {
  const React = require('react');
  const { View, ScrollView } = require('react-native');
  return {
    BottomSheetModal: React.forwardRef(
      ({ children }: { children: React.ReactNode; onDismiss?: () => void }, ref: React.Ref<unknown>) => {
        React.useImperativeHandle(ref, () => ({
          present: jest.fn(),
          dismiss: jest.fn(),
        }));
        return <View>{children}</View>;
      }
    ),
    BottomSheetScrollView: ({ children }: { children: React.ReactNode }) => (
      <ScrollView>{children}</ScrollView>
    ),
  };
});

