import { NextFunction, Request, Response } from 'express';
import { AnyZodObject, ZodEffects, ZodTypeAny } from 'zod';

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
    next();
  };
}
