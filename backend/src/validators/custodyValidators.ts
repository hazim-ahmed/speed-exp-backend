import { z } from 'zod';
import { dateOnlySchema, nonNegativeMoneySchema, positiveMoneySchema } from './common';

export const createCustodySchema = z.object({
  holderUserId: z.number().int().positive().optional(),
  name: z.string().trim().min(1, 'اسم العهدة مطلوب').max(150),
  openedOn: dateOnlySchema,
  openingBalance: nonNegativeMoneySchema.optional().default('0.00'),
});

export const custodyStatementQuerySchema = z.object({
  fromDate: dateOnlySchema.optional(),
  toDate: dateOnlySchema.optional(),
});

export const transferCustodySchema = z.object({
  targetCustodyId: z.number().int().positive('معرف العهدة المستلمة مطلوب'),
  amount: positiveMoneySchema,
  effectiveDate: dateOnlySchema,
  note: z.string().trim().max(300).optional().nullable(),
});
