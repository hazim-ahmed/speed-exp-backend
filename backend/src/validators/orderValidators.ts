import { z } from 'zod';
import { dateOnlySchema } from './common';

export const orderItemSchema = z.object({
  itemName: z.string().trim().min(1, 'اسم الصنف مطلوب').max(255),
  quantity: z
    .string()
    .trim()
    .regex(/^\d+(\.\d{1,2})?$/, 'الكمية غير صالحة')
    .refine((v) => Number(v) > 0, 'الكمية يجب أن تكون أكبر من صفر'),
  unit: z.string().trim().min(1, 'الوحدة مطلوبة').max(50).optional().default('وحدة'),
  notes: z.string().trim().max(500).nullable().optional(),
});

export const createOrderSchema = z.object({
  projectId: z.number().int().positive('يجب اختيار المشروع'),
  contractorId: z.number().int().positive().optional(),
  neededByDate: dateOnlySchema.nullable().optional(),
  notes: z.string().trim().max(1500).nullable().optional(),
  items: z.array(orderItemSchema).min(1, 'يجب إضافة صنف واحد على الأقل').max(50),
});

export const updateOrderSchema = z.object({
  neededByDate: dateOnlySchema.nullable().optional(),
  notes: z.string().trim().max(1500).nullable().optional(),
  supervisorNote: z.string().trim().max(1500).nullable().optional(),
  items: z.array(orderItemSchema).min(1, 'يجب وجود صنف واحد على الأقل').max(50).optional(),
});

export const approveOrderSchema = z.object({
  supervisorNote: z.string().trim().max(1500).nullable().optional(),
  items: z.array(orderItemSchema).min(1).max(50).optional(),
});

export const rejectOrderSchema = z.object({
  reason: z.string().trim().min(2, 'يرجى كتابة سبب الرفض').max(1000),
});

export const cancelOrderSchema = z.object({
  reason: z.string().trim().max(1000).nullable().optional(),
});

export const deliverOrderItemSchema = z.object({
  id: z.number().int().positive(),
  receivedQuantity: z
    .string()
    .trim()
    .regex(/^\d+(\.\d{1,2})?$/, 'الكمية المستلمة غير صالحة'),
});

export const deliverOrderSchema = z.object({
  deliveryNote: z.string().trim().max(1500).nullable().optional(),
  items: z.array(deliverOrderItemSchema).optional(),
});

export const procurementOrderSchema = z.object({
  procurementStatus: z.enum(['available', 'unavailable', 'provided']),
  procurementNote: z.string().trim().max(1500).nullable().optional(),
});

export const listOrdersQuerySchema = z.object({
  status: z.enum(['pending', 'approved', 'delivered', 'rejected', 'cancelled']).optional(),
  procurementStatus: z.enum(['pending', 'available', 'unavailable', 'provided']).optional(),
  projectId: z
    .string()
    .regex(/^\d+$/)
    .transform(Number)
    .optional(),
  contractorId: z
    .string()
    .regex(/^\d+$/)
    .transform(Number)
    .optional(),
});
