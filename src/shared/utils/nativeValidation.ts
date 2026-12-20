/** A locally authored input/business validation; never use this class to wrap API or database failures. */
export class NativeValidationError extends Error {}
