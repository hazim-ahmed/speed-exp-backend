import { z } from 'zod';
import { dateOnlySchema, signedNonZeroMoneySchema } from './common';

export const createRevenueSchema = z.object({
  clientName: z.string().trim().min(1, 'اسم العميل مطلوب').max(200),
  amount: signedNonZeroMoneySchema,
  effectiveDate: dateOnlySchema,
  referenceNo: z.string().trim().max(100).optional().nullable(),
  description: z.string().trim().optional().nullable(),
  relatedEntryId: z.number().int().positive().optional().nullable(),
});

export const createCostEntrySchema = z.object({
  costType: z.enum(['contractor_work', 'direct_expense']),
  contractorAccountId: z.number().int().positive().optional().nullable(),
  expenseCategoryId: z.number().int().positive().optional().nullable(),
  amount: signedNonZeroMoneySchema,
  effectiveDate: dateOnlySchema,
  referenceNo: z.string().trim().max(100).optional().nullable(),
  description: z.string().trim().optional().nullable(),
  relatedEntryId: z.number().int().positive().optional().nullable(),
});

export const projectPnlQuerySchema = z.object({
  asOfDate: dateOnlySchema.optional(),
});

export const dailyJournalQuerySchema = z.object({
  date: dateOnlySchema.optional(),
  fromDate: dateOnlySchema.optional(),
  toDate: dateOnlySchema.optional(),
  projectId: z.coerce.number().int().positive().optional(),
  contractorId: z.coerce.number().int().positive().optional(),
  bankAccountId: z.coerce.number().int().positive().optional(),
  paymentMethod: z.enum(['cash', 'bank_transfer', 'cheque']).optional(),
  direction: z.enum(['receipt', 'disbursement']).optional(),
});
