jest.mock('../restoreRecipeCache', () => ({restoreRecipeCache: jest.fn(async () => undefined)}));
import React from 'react';
import {Text} from 'react-native';
import {act, fireEvent, render} from '@testing-library/react-native';
const mockCount = jest.fn();
const mockDatabase = {get: () => ({query: () => ({fetchCount: mockCount})})};
jest.mock('@shared/hooks/useDatabase', () => ({useDatabase: () => mockDatabase}));
jest.mock('@shared/utils/nativeFailure', () => ({recordNativeFailure: jest.fn(() => 'startup-reference')}));
import {DatabaseReadyGate} from '../DatabaseReadyGate';
const view = () => render(<DatabaseReadyGate><Text>Capturar ganado</Text></DatabaseReadyGate>);
it('enables capture only after the local adapter answers', async () => {
  let resolve!: (count: number) => void;
  mockCount.mockReturnValue(new Promise(r => {resolve = r;}));
  const screen = view();
  expect(screen.queryByText('Capturar ganado')).toBeNull();
  await act(async () => {resolve(12);});
  expect(screen.getByText('Capturar ganado')).toBeTruthy();
});
it('keeps data untouched, hides technical errors and permits a read-only retry', async () => {
  mockCount.mockRejectedValueOnce(new Error('SELECT secret FROM private_table'));
  const screen = view(); await act(async () => {await Promise.resolve();});
  expect(screen.getByText('Referencia: startup-reference')).toBeTruthy();
  expect(screen.queryByText(/SELECT/)).toBeNull(); expect(screen.queryByText('Capturar ganado')).toBeNull();
  mockCount.mockResolvedValueOnce(2);
  await act(async () => {fireEvent.press(screen.getByText('REINTENTAR APERTURA'));});
  expect(screen.getByText('Capturar ganado')).toBeTruthy();
});
it('offers recovery if the adapter stalls and ignores late completion of an abandoned attempt', async () => {
  jest.useFakeTimers();
  let resolve!: (count: number) => void;
  mockCount.mockReturnValue(new Promise(r => {resolve = r;}));
  const screen = view(); await act(async () => {await Promise.resolve();});
  act(() => jest.advanceTimersByTime(20000));
  expect(screen.getByText('REINTENTAR APERTURA')).toBeTruthy();
  await act(async () => {resolve(0);});
  expect(screen.queryByText('Capturar ganado')).toBeNull();
  screen.unmount(); jest.useRealTimers();
});
