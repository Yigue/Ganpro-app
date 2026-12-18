import {randomUUID} from 'expo-crypto';
/** Correlate operational failures without putting credentials, SQL or request bodies in logs or UI. */
export function recordNativeFailure(error:unknown,scope:string):string{
 const reference=randomUUID();
 console.error(JSON.stringify({reference,scope,name:error instanceof Error?error.name:'OperationalError'}));
 return reference;
}
