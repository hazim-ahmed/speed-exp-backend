import { z } from 'zod';
import { toDecimal } from '../utils/decimal';

export const dateOnlySchema = z
  .string()
  .regex(/^\d{4}-\d{2}-\d{2}$/, 'يجب أن يكون التاريخ بصيغة YYYY-MM-DD');

export const positiveMoneySchema = z
  .union([z.string(), z.number()])
  .transform((val) => String(val).trim())
  .refine(
    (val) => /^\d{1,12}(\.\d{1,2})?$/.test(val),
    'المبلغ يجب أن يكون رقمًا عشريًا بحد أقصى 12 خانة صحيحة وخانتين عشريتين',
  )
  .refine((val) => toDecimal(val).greaterThan(0), 'المبلغ يجب أن يكون أكبر من صفر')
  .transform((val) => toDecimal(val).toFixed(2));

export const nonNegativeMoneySchema = z
  .union([z.string(), z.number()])
  .transform((val) => String(val).trim())
  .refine(
    (val) => /^\d{1,12}(\.\d{1,2})?$/.test(val),
    'المبلغ يجب أن يكون رقمًا عشريًا بحد أقصى 12 خانة صحيحة وخانتين عشريتين',
  )
  .refine((val) => toDecimal(val).greaterThanOrEqualTo(0), 'المبلغ لا يمكن أن يكون سالبًا')
  .transform((val) => toDecimal(val).toFixed(2));

export const signedNonZeroMoneySchema = z
  .union([z.string(), z.number()])
  .transform((val) => String(val).trim())
  .refine(
    (val) => /^-?\d{1,12}(\.\d{1,2})?$/.test(val),
    'المبلغ يجب أن يكون رقمًا عشريًا بحد أقصى 12 خانة صحيحة وخانتين عشريتين',
  )
  .refine((val) => !toDecimal(val).isZero(), 'المبلغ لا يمكن أن يساوي صفرًا')
  .transform((val) => toDecimal(val).toFixed(2));

export const idParamSchema = z.object({
  id: z.coerce.number().int().positive('المعرف يجب أن يكون رقمًا صحيحًا موجبًا'),
});
