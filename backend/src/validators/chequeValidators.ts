import { z } from 'zod';
import { dateOnlySchema } from './common';

export const chequeEventInputSchema = z.object({
  eventDate: dateOnlySchema,
  note: z.string().trim().optional().nullable(),
});

export const listChequesQuerySchema = z.object({
  status: z.enum(['issued', 'delivered', 'cleared', 'bounced', 'cancelled']).optional(),
  bankAccountId: z.coerce.number().int().positive().optional(),
  fromDueDate: dateOnlySchema.optional(),
  toDueDate: dateOnlySchema.optional(),
});
