import {randomUUID} from 'expo-crypto';
/** Correlate operational failures without putting credentials, SQL or request bodies in logs or UI. */
export function recordNativeFailure(error:unknown,scope:string):string{
 const reference=randomUUID();
 const knownNames = new Set(['Error', 'TypeError', 'RangeError', 'SyntaxError', 'AbortError']);
 const name = error instanceof Error && knownNames.has(error.name) ? error.name : 'OperationalError';
 console.error(JSON.stringify({reference,scope,name}));
 return reference;
}
