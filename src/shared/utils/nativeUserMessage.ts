import {recordNativeFailure} from './nativeFailure';
/** Only explicit, locally authored business validation may be displayed verbatim. */
import {NativeValidationError} from './nativeValidation';
export {NativeValidationError} from './nativeValidation';
export function nativeUserMessage(error: unknown, scope: string, fallback: string): string {
  if (error instanceof NativeValidationError) return error.message;
  return `${fallback} Conservá la captura y reintentá. Referencia: ${recordNativeFailure(error, scope)}`;
}
