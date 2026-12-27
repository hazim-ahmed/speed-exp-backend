import { z } from 'zod';
import { USER_ROLES } from '../models/User';
import { dateOnlySchema, nonNegativeMoneySchema } from './common';

export const userRoleSchema = z.enum(USER_ROLES);

export const supervisorCodeSchema = z
  .string()
  .trim()
  .regex(/^\d{2}$/, 'رمز المشرف يجب أن يتكون من رقمين (مثال: 01)');

export const openCustodySchema = z.object({
  custodyName: z.string().trim().min(1, 'اسم العهدة مطلوب').max(150),
  openingAmount: nonNegativeMoneySchema.optional().default('0.00'),
  openedOn: dateOnlySchema,
});

export const createUserSchema = z.object({
  companyIds: z.array(z.number().int().positive()).min(1).optional(),
  fullName: z.string().trim().min(1, 'الاسم الكامل مطلوب').max(200),
  loginName: z.string().trim().min(2, 'اسم الدخول يجب أن يكون حرفين على الأقل').max(100),
  password: z.string().min(6, 'كلمة المرور يجب أن تكون 6 أحرف على الأقل').max(128),
  role: userRoleSchema.optional().default('admin'),
  supervisorCode: supervisorCodeSchema.nullable().optional(),
  contractorId: z.number().int().positive().nullable().optional(),
  canCreateSupervisors: z.boolean().optional().default(false),
  canCreateDisbursementOrders: z.boolean().optional().default(false),
  isActive: z.boolean().optional().default(true),
  assignedProjectIds: z.array(z.number().int().positive()).optional(),
  openCustody: openCustodySchema.optional(),
});

export const updateUserSchema = z
  .object({
    companyIds: z.array(z.number().int().positive()).min(1).optional(),
    fullName: z.string().trim().min(1, 'الاسم الكامل مطلوب').max(200).optional(),
    role: userRoleSchema.optional(),
    supervisorCode: supervisorCodeSchema.nullable().optional(),
    contractorId: z.number().int().positive().nullable().optional(),
    canCreateSupervisors: z.boolean().optional(),
    canCreateDisbursementOrders: z.boolean().optional(),
    isActive: z.boolean().optional(),
    assignedProjectIds: z.array(z.number().int().positive()).optional(),
    password: z.string().min(6, 'كلمة المرور يجب أن تكون 6 أحرف على الأقل').max(128).optional(),
  })
  .refine((data) => Object.keys(data).length > 0, {
    message: 'يجب توفير حقل واحد على الأقل للتحديث',
  });

export const listUsersQuerySchema = z.object({
  role: userRoleSchema.optional(),
  isActive: z
    .enum(['true', 'false'])
    .transform((v) => v === 'true')
    .optional(),
});
