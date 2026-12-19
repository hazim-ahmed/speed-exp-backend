import { z } from 'zod';
import { dateOnlySchema, positiveMoneySchema } from './common';

export const createExtractSchema = z.object({
  contractorAccountId: z.number().int().positive('معرف حساب المقاول غير صالح'),
  amount: positiveMoneySchema,
  extractDate: dateOnlySchema,
  workSummary: z.string().trim().min(1, 'بيان الأعمال المنجزة مطلوب').max(2000),
  notes: z.string().trim().max(2000).optional().nullable(),
});

export const listExtractsQuerySchema = z.object({
  status: z.enum(['issued', 'partially_paid', 'paid', 'rejected', 'cancelled']).optional(),
  contractorAccountId: z.coerce.number().int().positive().optional(),
  projectId: z.coerce.number().int().positive().optional(),
  supervisorUserId: z.coerce.number().int().positive().optional(),
  q: z.string().trim().max(100).optional(),
});

export const cancelExtractSchema = z
  .object({
    reason: z.string().trim().max(500).optional(),
  })
  .optional();

export const rejectExtractSchema = z.object({
  reason: z.string().trim().min(2, 'يرجى إدخال سبب الرفض').max(500),
});
