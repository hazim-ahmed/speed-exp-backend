import { z } from 'zod';
import { dateOnlySchema, nonNegativeMoneySchema, positiveMoneySchema } from './common';

const EXPENSE_CATEGORY_REQUIRED = 'يجب تحديد بند المصروف لحساب المقاول في المشروع';

export const createContractorSchema = z.object({
  name: z.string().trim().min(1, 'اسم المقاول مطلوب').max(200),
  phone: z.string().trim().max(50).optional().nullable(),
  referenceNo: z.string().trim().max(100).optional().nullable(),
});

export const updateContractorSchema = z.object({
  name: z.string().trim().min(1).max(200).optional(),
  phone: z.string().trim().max(50).optional().nullable(),
  referenceNo: z.string().trim().max(100).optional().nullable(),
  isActive: z.boolean().optional(),
});

export const createContractorAccountSchema = z
  .object({
    contractorId: z.number().int().positive('معرف المقاول مطلوب'),
    projectId: z.number().int().positive('معرف المشروع مطلوب'),
    expenseCategoryId: z
      .number({
        required_error: EXPENSE_CATEGORY_REQUIRED,
        invalid_type_error: EXPENSE_CATEGORY_REQUIRED,
      })
      .int(EXPENSE_CATEGORY_REQUIRED)
      .positive(EXPENSE_CATEGORY_REQUIRED),
    agreementMode: z.enum(['fixed', 'open']).optional().default('fixed'),
    originalAgreedAmount: nonNegativeMoneySchema.optional(),
    openingPaidAmount: nonNegativeMoneySchema.optional(),
    openingPaidNote: z.string().trim().max(500).optional().nullable(),
    openingPaidAsOf: dateOnlySchema.optional().nullable(),
    agreedOn: dateOnlySchema,
    workDescription: z.string().trim().min(1, 'وصف العمل مطلوب'),
    agreementReference: z.string().trim().max(150).optional().nullable(),
  })
  .superRefine((data, ctx) => {
    if (data.agreementMode === 'fixed' && data.originalAgreedAmount === undefined) {
      ctx.addIssue({
        code: z.ZodIssueCode.custom,
        path: ['originalAgreedAmount'],
        message: 'قيمة الاتفاق الأصلية مطلوبة للحساب ذي الاتفاق المحدد',
      });
    }
  })
  .transform((data) => ({
    ...data,
    originalAgreedAmount:
      data.agreementMode === 'open'
        ? (data.originalAgreedAmount ?? '0.00')
        : data.originalAgreedAmount!,
  }));

export const createAdjustmentSchema = z.object({
  adjustmentType: z.enum(['increase', 'decrease']),
  amount: positiveMoneySchema,
  effectiveDate: dateOnlySchema,
  reason: z.string().trim().min(1, 'سبب التعديل مطلوب'),
});

export const contractorStatementQuerySchema = z.object({
  asOfDate: dateOnlySchema.optional(),
});
