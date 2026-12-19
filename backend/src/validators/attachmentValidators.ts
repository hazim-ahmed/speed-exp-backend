import { z } from 'zod';

const optionalPositiveIntFromMultipart = z.preprocess(
  (val) => {
    if (val === undefined || val === null) return undefined;
    if (typeof val === 'string') {
      const trimmed = val.trim();
      return trimmed === '' ? undefined : trimmed;
    }
    return val;
  },
  z
    .union([z.number(), z.string()])
    .superRefine((val, ctx) => {
      if (typeof val === 'number') {
        if (!Number.isInteger(val) || val <= 0) {
          ctx.addIssue({
            code: z.ZodIssueCode.custom,
            message: 'المعرف يجب أن يكون رقمًا صحيحًا موجبًا',
          });
        }
        return;
      }
      if (!/^\d+$/.test(val)) {
        ctx.addIssue({
          code: z.ZodIssueCode.custom,
          message: 'المعرف يجب أن يكون رقمًا صحيحًا موجبًا',
        });
        return;
      }
      const parsed = Number(val);
      if (!Number.isSafeInteger(parsed) || parsed <= 0) {
        ctx.addIssue({
          code: z.ZodIssueCode.custom,
          message: 'المعرف يجب أن يكون رقمًا صحيحًا موجبًا',
        });
      }
    })
    .transform((val) => (typeof val === 'number' ? val : Number(val)))
    .optional(),
);

const attachmentTypeSchema = z.preprocess(
  (val) => {
    if (typeof val === 'string' && val.trim() === '') {
      return undefined;
    }
    return val;
  },
  z
    .string({ invalid_type_error: 'نوع المرفق يجب أن يكون نصًا' })
    .trim()
    .min(1, 'نوع المرفق لا يمكن أن يكون فارغًا')
    .max(40, 'نوع المرفق طويل جدًا (الحد الأقصى 40 حرفًا)')
    .optional()
    .default('other'),
);

export const uploadAttachmentSchema = z
  .object({
    voucherId: optionalPositiveIntFromMultipart,
    chequeEventId: optionalPositiveIntFromMultipart,
    extractId: optionalPositiveIntFromMultipart,
    attachmentType: attachmentTypeSchema,
  })
  .refine(
    (data) =>
      data.voucherId !== undefined ||
      data.chequeEventId !== undefined ||
      data.extractId !== undefined,
    {
      message: 'يجب ربط المرفق بسند أو بحدث شيك أو بمستخلص على الأقل',
    },
  );
