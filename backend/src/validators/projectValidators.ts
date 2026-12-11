import { z } from 'zod';

export const createProjectSchema = z.object({
  costCenterCode: z
    .string()
    .trim()
    .min(1, 'رقم مركز التكلفة مطلوب')
    .max(50, 'رقم مركز التكلفة طويل جدًا'),
  name: z.string().trim().min(1, 'اسم المشروع مطلوب').max(200),
  status: z.enum(['active', 'completed', 'on_hold']).optional().default('active'),
});

export const updateProjectSchema = z.object({
  name: z.string().trim().min(1).max(200).optional(),
  status: z.enum(['active', 'completed', 'on_hold']).optional(),
});

export const listProjectsQuerySchema = z.object({
  status: z.enum(['active', 'completed', 'on_hold']).optional(),
  search: z.string().trim().optional(),
});

export const createExpenseCategorySchema = z.object({
  name: z.string().trim().min(1, 'اسم بند المصروف مطلوب').max(150),
});

export const updateExpenseCategorySchema = z.object({
  name: z.string().trim().min(1).max(150).optional(),
  isActive: z.boolean().optional(),
});
