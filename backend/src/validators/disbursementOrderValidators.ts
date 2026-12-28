import { z } from 'zod';
import { dateOnlySchema, positiveMoneySchema } from './common';

export const createDisbursementOrderSchema = z
  .object({
    beneficiaryName: z.string().trim().min(2, 'اسم المستفيد مطلوب').max(200),
    beneficiaryPhone: z.string().trim().max(50).nullable().optional(),
    projectId: z.number().int().positive().nullable().optional(),
    expenseCategoryId: z.number().int().positive().nullable().optional(),
    orderDate: dateOnlySchema,
    amount: positiveMoneySchema,
    purposeSummary: z.string().trim().min(2, 'بيان الصرف مطلوب').max(1500),
    notes: z.string().trim().max(1500).nullable().optional(),
  })
  .refine((data) => !data.projectId || Boolean(data.expenseCategoryId), {
    message: 'يجب تحديد بند المصروف لأمر الصرف المرتبط بمشروع',
    path: ['expenseCategoryId'],
  });

export const rejectDisbursementOrderSchema = z.object({
  reason: z.string().trim().min(2, 'سبب الرفض مطلوب').max(1000),
});

export const cancelDisbursementOrderSchema = z.object({
  reason: z.string().trim().max(1000).nullable().optional(),
});

export const payDisbursementOrderSchema = z
  .object({
    amount: positiveMoneySchema,
    paymentMethod: z.enum(['cash', 'bank_transfer']),
    voucherDate: dateOnlySchema,
    bankAccountId: z.union([z.number(), z.string().regex(/^\d+$/).transform(Number)]).pipe(z.number().int().positive()).nullable().optional(),
    bankReference: z.string().trim().max(120).nullable().optional(),
    notes: z.string().trim().max(1500).nullable().optional(),
    idempotencyKey: z.string().trim().min(4).max(120).optional(),
  })
  .superRefine((data, ctx) => {
    if (data.paymentMethod === 'bank_transfer' && !data.bankAccountId) {
      ctx.addIssue({
        code: z.ZodIssueCode.custom,
        message: 'يجب اختيار الحساب البنكي عند الصرف بالتحويل',
        path: ['bankAccountId'],
      });
    }
  });

export const listDisbursementOrdersQuerySchema = z.object({
  status: z.enum(['issued', 'partially_paid', 'paid', 'rejected', 'cancelled']).optional(),
  projectId: z.coerce.number().int().positive().optional(),
  q: z.string().trim().max(120).optional(),
});
