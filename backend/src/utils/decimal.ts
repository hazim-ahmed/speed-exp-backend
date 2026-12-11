import Decimal from 'decimal.js';

Decimal.set({
  precision: 28,
  rounding: Decimal.ROUND_HALF_UP,
});

export type DecimalInput = Decimal.Value | null | undefined;

export function toDecimal(value: DecimalInput): Decimal {
  if (value === null || value === undefined || value === '') {
    return new Decimal(0);
  }
  return new Decimal(value);
}

export function formatMoney(value: DecimalInput): string {
  return toDecimal(value).toFixed(2);
}

export function sumMoney(values: DecimalInput[]): Decimal {
  return values.reduce<Decimal>((acc, item) => acc.plus(toDecimal(item)), new Decimal(0));
}

export function isPositiveMoney(value: DecimalInput): boolean {
  return toDecimal(value).greaterThan(0);
}

export function isNonNegativeMoney(value: DecimalInput): boolean {
  return toDecimal(value).greaterThanOrEqualTo(0);
}
