import { z } from 'zod';
import { dateOnlySchema, nonNegativeMoneySchema } from './common';

export const createBankAccountSchema = z.object({
  bankName: z.string().trim().min(1, 'اسم البنك مطلوب').max(150),
  accountLabel: z.string().trim().min(1, 'تسمية الحساب مطلوبة').max(150),
  accountLast4: z
    .string()
    .trim()
    .regex(/^\d{4}$/, 'آخر 4 أرقام من الحساب يجب أن تتكون من 4 أرقام'),
  openedOn: dateOnlySchema,
  openingBalance: nonNegativeMoneySchema.optional().default('0.00'),
});

export const bankStatementQuerySchema = z.object({
  fromDate: dateOnlySchema.optional(),
  toDate: dateOnlySchema.optional(),
});
