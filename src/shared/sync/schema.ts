import {z} from 'zod';
type JsonValue=string|number|boolean|null|JsonValue[]|{[key:string]:JsonValue};
// Additive server columns can contain formula snapshots ignored by the native v3 schema.
const value:z.ZodType<JsonValue>=z.lazy(()=>z.union([z.string(),z.number().finite(),z.boolean(),z.null(),z.array(value),z.record(z.string(),value)]));
const record=z.object({id:z.string()}).catchall(value);
export const syncResponseSchema=z.object({
  timestamp:z.number().int().nonnegative(),
  changes:z.record(z.string(),z.object({created:z.array(record),updated:z.array(record),deleted:z.array(z.string())})),
  ganpro:z.unknown().optional(),
});
