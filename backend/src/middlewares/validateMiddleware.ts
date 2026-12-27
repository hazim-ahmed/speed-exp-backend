import { NextFunction, Request, Response } from 'express';
import { AnyZodObject, ZodEffects, ZodTypeAny } from 'zod';
import { assertBranchRecord } from '../services/branchAccessService';

type SchemaType = AnyZodObject | ZodEffects<ZodTypeAny> | ZodTypeAny;

export interface ValidationSchemas {
  body?: SchemaType;
  query?: SchemaType;
  params?: SchemaType;
}

export function validate(schemas: ValidationSchemas) {
  return async (req: Request, _res: Response, next: NextFunction): Promise<void> => {
    if (schemas.params) {
      const parsedParams = await schemas.params.parseAsync(req.params);
      Object.assign(req.params, parsedParams);
    }
    if (schemas.query) {
      const parsedQuery = await schemas.query.parseAsync(req.query);
      (req as Request & { validatedQuery?: unknown }).validatedQuery = parsedQuery;
    }
    if (schemas.body) {
      req.body = await schemas.body.parseAsync(req.body);
    }
    if (req.user) {
      const references: Record<string, string> = {
        projectId: 'projects', contractorId: 'contractors', contractorAccountId: 'contractor-accounts',
        bankAccountId: 'bank-accounts', expenseCategoryId: 'expense-categories',
        voucherId: 'vouchers', relatedVoucherId: 'vouchers', extractId: 'extracts',
        relatedLineId: 'lines', revenueEntryId: 'revenues', costEntryId: 'costs',
        chequeEventId: 'cheque-events', targetCustodyId: 'custody', holderUserId: 'users',
      };
      const check = async (value: unknown): Promise<void> => {
        if (Array.isArray(value)) { for (const item of value) await check(item); return; }
        if (!value || typeof value !== 'object') return;
        for (const [key, item] of Object.entries(value)) {
          if (references[key] && item != null) await assertBranchRecord(references[key], Number(item), req.user!.companyId);
          else if (key === 'assignedProjectIds' && Array.isArray(item)) {
            for (const id of item) await assertBranchRecord('projects', Number(id), req.user!.companyId);
          } else if (typeof item === 'object') await check(item);
        }
      };
      await check(req.body);
      await check((req as Request & { validatedQuery?: unknown }).validatedQuery);
    }
    next();
  };
}
