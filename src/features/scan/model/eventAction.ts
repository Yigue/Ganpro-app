import type {EventoTipoType} from '@core/constants/eventTypes';
import type {CategoriaType} from '@core/constants/categories';
export type LocalAction = EventoTipoType | 'CAMBIO_CATEGORIA';
export type TactoResultado = 'prenada' | 'vacia';
export interface EventActionProps {visible: boolean; rfid: string; onClose: () => void}
export interface EventFieldsProps {
  action: LocalAction | null;
  peso: string;
  notas: string;
  lotes: {id: string; nombre: string}[];
  currentLoteId: string | null;
  loteDestinoId: string | null;
  categoria: CategoriaType | null;
  sexo: string | null;
  tactoResultado: TactoResultado | null;
  setPeso: (value: string) => void;
  setNotas: (value: string) => void;
  setLoteDestinoId: (id: string) => void;
  setCategoria: (value: CategoriaType) => void;
  setTactoResultado: (value: TactoResultado | null) => void;
}
