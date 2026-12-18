/** Parse local decimal input without silently truncating commas or text. */
export function parseDecimal(value: string): number | null {
  const text = value.trim();
  if (!/^-?\d+(?:[.,]\d+)?$/.test(text)) return null;
  const number = Number(text.replace(',', '.'));
  return Number.isFinite(number) ? number : null;
}
export function positiveWeight(value: string): number | null {
  const number = parseDecimal(value);
  return number != null && number > 0 && number <= 9999 ? number : null;
}
