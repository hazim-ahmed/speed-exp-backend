import { z } from 'zod';

export const setDefaultCompanySchema = z.object({
  companyId: z.number().int().positive('معرف الشركة مطلوب'),
});

export const updateCompanySchema = z
  .object({
    name: z.string().trim().min(1, 'اسم الشركة مطلوب').max(200).optional(),
    legalName: z.string().trim().max(250).nullable().optional(),
    crNumber: z.string().trim().max(100).nullable().optional(),
    vatNumber: z.string().trim().max(100).nullable().optional(),
    address: z.string().trim().max(1000).nullable().optional(),
    phone: z.string().trim().max(60).nullable().optional(),
  })
  .refine((data) => Object.keys(data).length > 0, {
    message: 'يجب توفير حقل واحد على الأقل للتحديث',
  });
