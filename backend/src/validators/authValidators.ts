import { z } from 'zod';

export const loginSchema = z.object({
  loginName: z.string().trim().min(1, 'اسم الدخول مطلوب'),
  password: z.string().min(1, 'كلمة المرور مطلوبة'),
});
