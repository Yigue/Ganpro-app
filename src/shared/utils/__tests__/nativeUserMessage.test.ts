import {nativeUserMessage, NativeValidationError} from '../nativeUserMessage';
import {recordNativeFailure} from '../nativeFailure';
afterEach(() => jest.restoreAllMocks());
it('shows only explicitly authored validation messages', () => {
  const log = jest.spyOn(console, 'error').mockImplementation(() => undefined);
  expect(nativeUserMessage(new NativeValidationError('Ingresá un peso positivo.'), 'weight.save', 'No se pudo guardar.')).toBe('Ingresá un peso positivo.');
  expect(log).not.toHaveBeenCalled();
});
it('correlates technical failures without exposing SQL, credentials or a custom error name', () => {
  const log = jest.spyOn(console, 'error').mockImplementation(() => undefined);
  const failure = new Error('SELECT private FROM table postgres://user:secret'); failure.name = 'https://private/secret';
  const message = nativeUserMessage(failure, 'weight.save', 'No se pudo guardar.');
  expect(message).toContain('Referencia:');
  recordNativeFailure(failure, 'weight.test');
  expect(JSON.stringify({message, logs: log.mock.calls})).not.toMatch(/SELECT|postgres|secret|https/);
});
