import { Request, Response } from 'express';
import { ErrorCodes } from '../errors/errorCodes';

export function notFoundHandler(req: Request, res: Response): void {
  res.status(404).json({
    success: false,
    error: {
      code: ErrorCodes.NOT_FOUND,
      message: `المسار المطلوب غير موجود: ${req.method} ${req.originalUrl}`,
    },
  });
}
