import { z } from 'zod';

export const loginSchema = z.object({
  loginName: z.string().trim().min(1, 'اسم الدخول مطلوب'),
  password: z.string().min(1, 'كلمة المرور مطلوبة'),
});

export const changePasswordSchema = z.object({
  currentPassword: z.string().min(1, 'كلمة المرور الحالية مطلوبة'),
  newPassword: z.string().min(6, 'كلمة المرور الجديدة يجب أن تكون 6 أحرف على الأقل'),
});
