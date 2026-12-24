import { z } from 'zod';
import { dateOnlySchema, positiveMoneySchema } from './common';

export const voucherLineInputSchema = z.object({
  amount: positiveMoneySchema,
  projectId: z.number().int().positive().optional().nullable(),
  contractorAccountId: z.number().int().positive().optional().nullable(),
  expenseCategoryId: z.number().int().positive().optional().nullable(),
  revenueEntryId: z.number().int().positive().optional().nullable(),
  costEntryId: z.number().int().positive().optional().nullable(),
  extractId: z.number().int().positive().optional().nullable(),
  relatedLineId: z.number().int().positive().optional().nullable(),
  description: z.string().trim().optional().nullable(),
});

export const draftChequeInputSchema = z.object({
  bankAccountId: z.number().int().positive().optional(),
  chequeNo: z.string().trim().min(1, 'رقم الشيك مطلوب').max(100),
  issuedOn: dateOnlySchema,
  dueOn: dateOnlySchema,
});

export const createVoucherSchema = z
  .object({
    direction: z.enum(['receipt', 'disbursement']),
    purpose: z.enum([
      'contractor_payment',
      'direct_expense',
      'client_receipt',
      'custody_funding',
      'custody_return',
      'correction',
      'other',
    ]),
    paymentMethod: z.enum(['cash', 'bank_transfer', 'cheque']),
    amount: positiveMoneySchema,
    voucherDate: dateOnlySchema,
    partyName: z.string().trim().min(1, 'اسم الطرف مطلوب').max(200),
    description: z.string().trim().optional().nullable(),
    relatedVoucherId: z.number().int().positive().optional().nullable(),
    bankAccountId: z.number().int().positive().optional().nullable(),
    bankReference: z.string().trim().max(150).optional().nullable(),
    bankExecutionDate: dateOnlySchema.optional().nullable(),
    cheque: draftChequeInputSchema.optional().nullable(),
    extractOverrideReason: z
      .string()
      .trim()
      .min(3, 'سبب الاستثناء يجب ألا يقل عن 3 أحرف')
      .max(500)
      .nullable()
      .optional(),
    lines: z.array(voucherLineInputSchema).min(1, 'يجب إضافة سطر واحد على الأقل للسند'),
  })
  .superRefine((data, ctx) => {
    if (
      (data.purpose === 'contractor_payment' || data.purpose === 'direct_expense') &&
      data.direction !== 'disbursement'
    ) {
      ctx.addIssue({
        code: z.ZodIssueCode.custom,
        path: ['direction'],
        message: 'سندات دفعات المقاولين والمصروفات المباشرة يجب أن تكون سندات صرف (disbursement)',
      });
    } else if (data.purpose === 'client_receipt' && data.direction !== 'receipt') {
      ctx.addIssue({
        code: z.ZodIssueCode.custom,
        path: ['direction'],
        message: 'سند قبض العميل يجب أن يكون سند قبض (receipt)',
      });
    } else if (data.purpose === 'custody_funding') {
      if (data.direction !== 'receipt') {
        ctx.addIssue({
          code: z.ZodIssueCode.custom,
          path: ['direction'],
          message: 'تمويل العهدة يجب أن يكون سند قبض (receipt)',
        });
      }
      if (data.paymentMethod !== 'cash' && data.paymentMethod !== 'bank_transfer') {
        ctx.addIssue({
          code: z.ZodIssueCode.custom,
          path: ['paymentMethod'],
          message: 'تمويل العهدة يجب أن يكون نقدًا (cash) أو عبر التحويل البنكي (bank_transfer)',
        });
      }
    } else if (data.purpose === 'custody_return') {
      if (data.direction !== 'disbursement') {
        ctx.addIssue({
          code: z.ZodIssueCode.custom,
          path: ['direction'],
          message: 'إرجاع العهدة يجب أن يكون سند صرف (disbursement)',
        });
      }
      if (data.paymentMethod !== 'bank_transfer') {
        ctx.addIssue({
          code: z.ZodIssueCode.custom,
          path: ['paymentMethod'],
          message: 'إرجاع العهدة يجب أن يكون عبر التحويل البنكي (bank_transfer)',
        });
      }
    }
  });

export const updateVoucherSchema = createVoucherSchema;

export const cancelDraftSchema = z
  .object({
    reason: z.string().trim().optional(),
  })
  .optional();

export const confirmVoucherSchema = z
  .object({
    bankAccountId: z.number().int().positive().optional(),
    bankReference: z.string().trim().max(150).optional(),
    bankExecutionDate: dateOnlySchema.optional(),
    cheque: draftChequeInputSchema.optional(),
  })
  .optional();

export const correctVoucherSchema = z.object({
  paymentMethod: z.enum(['cash', 'bank_transfer']).optional(),
  voucherDate: dateOnlySchema,
  reason: z.string().trim().min(1, 'سبب الإلغاء أو التصحيح مطلوب'),
  partyName: z.string().trim().min(1).max(200).optional(),
  description: z.string().trim().optional().nullable(),
  bankAccountId: z.number().int().positive().optional().nullable(),
  bankReference: z.string().trim().max(150).optional().nullable(),
  bankExecutionDate: dateOnlySchema.optional().nullable(),
  lines: z
    .array(
      z.object({
        relatedLineId: z.number().int().positive('معرف السطر الأصلي مطلوب'),
        amount: positiveMoneySchema,
        description: z.string().trim().optional().nullable(),
      }),
    )
    .min(1, 'يجب تحديد سطر واحد على الأقل للتصحيح'),
});

export const listVouchersQuerySchema = z.object({
  status: z.enum(['draft', 'confirmed', 'cancelled']).optional(),
  direction: z.enum(['receipt', 'disbursement']).optional(),
  purpose: z
    .enum([
      'contractor_payment',
      'direct_expense',
      'client_receipt',
      'custody_funding',
      'custody_return',
      'correction',
      'other',
    ])
    .optional(),
  paymentMethod: z.enum(['cash', 'bank_transfer', 'cheque']).optional(),
  projectId: z.coerce.number().int().positive().optional(),
  contractorId: z.coerce.number().int().positive().optional(),
  bankAccountId: z.coerce.number().int().positive().optional(),
  fromDate: dateOnlySchema.optional(),
  toDate: dateOnlySchema.optional(),
  q: z.string().trim().max(100).optional(),
  page: z.coerce.number().int().positive().optional(),
  limit: z.coerce.number().int().min(1).max(200).optional(),
});
