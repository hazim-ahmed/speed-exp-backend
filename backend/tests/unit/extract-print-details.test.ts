import { describe, expect, it } from 'vitest';
import { createExtractSchema } from '../../src/validators/extractValidators';

const details = {
  schemaVersion: 1 as const,
  items: [{ description: 'Concrete', unit: 'm3', previousQuantity: '10', currentQuantity: '12', unitPrice: '100', previousPaid: '500' }],
  bankDetails: { bankName: 'Bank', accountHolder: 'Contractor', iban: 'SA00' },
  signatories: { projectEngineer: 'A', siteEngineer: 'B', contractor: 'C', accountsManager: 'D', projectsManager: 'E', regionalManager: 'F' },
};

describe('contractor extract print details', () => {
  it('accepts and round-trips the documented optional details without deriving amount', () => {
    const parsed = createExtractSchema.parse({
      contractorAccountId: 1,
      amount: '1234.50',
      extractDate: '2026-12-30',
      workSummary: 'Work',
      printDetails: details,
    });
    expect(parsed.printDetails).toEqual({ ...details, items: [{ ...details.items[0], previousQuantity: '10.00', currentQuantity: '12.00', unitPrice: '100.00', previousPaid: '500.00' }] });
    expect(parsed.amount).toBe('1234.50');
  });

  it('rejects malformed details and more than 100 items', () => {
    expect(() => createExtractSchema.parse({ contractorAccountId: 1, amount: '1', extractDate: '2026-12-30', workSummary: 'Work', printDetails: { ...details, schemaVersion: 2 } })).toThrow();
    expect(() => createExtractSchema.parse({ contractorAccountId: 1, amount: '1', extractDate: '2026-12-30', workSummary: 'Work', printDetails: { ...details, items: Array.from({ length: 101 }, () => details.items[0]) } })).toThrow();
    expect(() => createExtractSchema.parse({ contractorAccountId: 1, amount: '1', extractDate: '2026-12-30', workSummary: 'Work', printDetails: { ...details, bankDetails: { ...details.bankDetails, extra: 'nope' } } })).toThrow();
    expect(() => createExtractSchema.parse({ contractorAccountId: 1, amount: '1', extractDate: '2026-12-30', workSummary: 'Work', printDetails: { ...details, items: [{ ...details.items[0], currentQuantity: '-1' }] } })).toThrow();
    expect(() => createExtractSchema.parse({ contractorAccountId: 1, amount: '1', extractDate: '2026-12-30', workSummary: 'Work', printDetails: { ...details, items: [{ ...details.items[0], currentQuantity: '1.234' }] } })).toThrow();
    expect(() => createExtractSchema.parse({ contractorAccountId: 1, amount: '1', extractDate: '2026-12-30', workSummary: 'Work', printDetails: { ...details, items: [{ ...details.items[0], currentQuantity: 'x' }] } })).toThrow();
  });
});
