import {Alert} from 'react-native';
import {render, fireEvent, waitFor, screen} from '@testing-library/react-native';
import {mockAnimal, mockCarenciaActiva, mockFindByRfid, mockGetCarenciaActivaDetalle, mockCreate, mockUpdateCategoria, mockTransferToLote} from './eventAction.fixture';
import { EventActionSheet } from '../EventActionSheet';

// ── Tests ──────────────────────────────────────────────────────────────────────

describe('EventActionSheet — Carencia', () => {
  beforeEach(() => {
    jest.clearAllMocks();
    mockFindByRfid.mockResolvedValue(mockAnimal);
  });

  it('shows carencia banner and disables Vacunación when animal is in carencia', async () => {
    mockGetCarenciaActivaDetalle.mockResolvedValue(mockCarenciaActiva);

    render(
      <EventActionSheet visible rfid="AR123456" onClose={jest.fn()} />
    );

    await waitFor(() => {
      expect(screen.getByText(/EN CARENCIA/i)).toBeTruthy();
    });

    const vacunacionBtn = screen.getByText('Vacunación').parent?.parent;
    expect(vacunacionBtn?.props.accessibilityState?.disabled).toBe(true);
  });

  it('does not show carencia banner when animal has no active carencia', async () => {
    mockGetCarenciaActivaDetalle.mockResolvedValue(null);

    render(
      <EventActionSheet visible rfid="AR123456" onClose={jest.fn()} />
    );

    await waitFor(() => {
      expect(mockGetCarenciaActivaDetalle).toHaveBeenCalled();
    });

    expect(screen.queryByText(/EN CARENCIA/i)).toBeNull();
  });
});

describe('EventActionSheet — TACTO resultado', () => {
  beforeEach(() => {
    jest.clearAllMocks();
    mockFindByRfid.mockResolvedValue(mockAnimal);
    mockGetCarenciaActivaDetalle.mockResolvedValue(null);
    mockCreate.mockResolvedValue({});
    mockUpdateCategoria.mockResolvedValue(undefined);
  });

  it('requires a result and records an empty diagnosis without changing category', async () => {
    const close = jest.fn();
    render(<EventActionSheet visible rfid="AR123456" onClose={close} />);
    await waitFor(() => expect(screen.getByRole('button', {name: 'Tacto'}).props.accessibilityState.disabled).toBe(false));
    fireEvent.press(screen.getByText('Tacto'));
    expect(screen.getByRole('button', {name: 'REGISTRAR EVENTO'}).props.accessibilityState.disabled).toBe(true);
    fireEvent.press(screen.getByText('Vacía'));
    fireEvent.press(screen.getByRole('button', {name: 'REGISTRAR EVENTO'}));
    await waitFor(() => expect(close).toHaveBeenCalledTimes(1));
    expect(mockCreate).toHaveBeenCalledWith(expect.objectContaining({animalId: mockAnimal.id, tipo: 'TACTO', tactoResultado: 'vacia', captureId: expect.any(String)}));
    expect(mockUpdateCategoria).not.toHaveBeenCalled();
    expect(mockTransferToLote).not.toHaveBeenCalled();
    expect(screen.getByText(/Para actualizar el ciclo/)).toBeTruthy();
  });

  it('preserves the same capture and result after a storage failure; prevents double submission', async () => {
    const alert = jest.spyOn(Alert, 'alert').mockImplementation(() => undefined);
    const close = jest.fn();
    mockCreate.mockRejectedValueOnce(new Error('private SQL detail'));
    render(<EventActionSheet visible rfid="AR123456" onClose={close} />);
    await waitFor(() => expect(screen.getByRole('button', {name: 'Tacto'}).props.accessibilityState.disabled).toBe(false));
    fireEvent.press(screen.getByText('Tacto'));
    fireEvent.press(screen.getByText('Preñada'));
    const save = screen.getByRole('button', {name: 'REGISTRAR EVENTO'});
    fireEvent.press(save); fireEvent.press(save);
    await waitFor(() => expect(alert).toHaveBeenCalled());
    expect(mockCreate).toHaveBeenCalledTimes(1);
    expect(close).not.toHaveBeenCalled();
    expect(alert.mock.calls[0][1]).toContain('Referencia:');
    expect(alert.mock.calls[0][1]).not.toContain('private SQL');
    fireEvent.press(screen.getByRole('button', {name: 'REGISTRAR EVENTO'}));
    await waitFor(() => expect(close).toHaveBeenCalledTimes(1));
    expect(mockCreate.mock.calls[1][0]).toEqual(mockCreate.mock.calls[0][0]);
    alert.mockRestore();
  });

  it.each([
    {sexo: 'M', categoria: 'Toro', estado: 'ACTIVO'},
    {sexo: 'H', categoria: 'Ternera', estado: 'ACTIVO'},
    {sexo: 'H', categoria: 'Vaca', estado: 'VENDIDO'},
  ])('disables pregnancy diagnosis for an ineligible animal: %j', async fields => {
    mockFindByRfid.mockResolvedValue({...mockAnimal, ...fields});
    render(<EventActionSheet visible rfid="AR123456" onClose={jest.fn()} />);
    await waitFor(() => expect(screen.getByText('sólo vientres activos')).toBeTruthy());
    expect(screen.getByRole('button', {name: 'Tacto'}).props.accessibilityState.disabled).toBe(true);
    fireEvent.press(screen.getByText('Tacto'));
    expect(screen.queryByText('RESULTADO DEL TACTO')).toBeNull();
    expect(mockCreate).not.toHaveBeenCalled();
  });
});
