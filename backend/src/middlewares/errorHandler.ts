import { NextFunction, Request, Response } from 'express';
import { MulterError } from 'multer';
import { ForeignKeyConstraintError, UniqueConstraintError, ValidationError as SequelizeValidationError } from 'sequelize';
import { ZodError } from 'zod';
import { logger } from '../config/logger';
import { AppError } from '../errors/AppError';
import { ErrorCodes } from '../errors/errorCodes';

export function errorHandler(
  err: unknown,
  req: Request,
  res: Response,
  _next: NextFunction,
): void {
  const reqMeta = {
    method: req.method,
    path: req.originalUrl,
    userId: req.user?.id,
  };

  if (err instanceof AppError) {
    logger.warn({ ...reqMeta, code: err.code, statusCode: err.statusCode, details: err.details }, err.message);
    res.status(err.statusCode).json({
      success: false,
      error: {
        code: err.code,
        message: err.message,
        ...(err.details !== undefined ? { details: err.details } : {}),
      },
    });
    return;
  }

  if (err instanceof ZodError) {
    const details = err.issues.map((issue) => ({
      field: issue.path.join('.'),
      message: issue.message,
    }));
    logger.warn({ ...reqMeta, code: ErrorCodes.VALIDATION_ERROR, details }, 'Validation failed');
    res.status(400).json({
      success: false,
      error: {
        code: ErrorCodes.VALIDATION_ERROR,
        message: 'البيانات المدخلة غير صالحة، يرجى مراجعة الحقول المطلوبة',
        details,
      },
    });
    return;
  }

  if (err instanceof MulterError) {
    if (err.code === 'LIMIT_FILE_SIZE') {
      res.status(400).json({
        success: false,
        error: {
          code: ErrorCodes.FILE_TOO_LARGE,
          message: 'حجم الملف يتجاوز الحد الأقصى المسموح به',
        },
      });
      return;
    }
    res.status(400).json({
      success: false,
      error: {
        code: ErrorCodes.VALIDATION_ERROR,
        message: 'تعذر معالجة الملف المرفق',
      },
    });
    return;
  }

  if (err instanceof UniqueConstraintError) {
    logger.warn({ ...reqMeta, err }, 'Database unique constraint violation');
    res.status(409).json({
      success: false,
      error: {
        code: ErrorCodes.DUPLICATE_RECORD,
        message: 'يوجد سجل مسجل مسبقًا بنفس البيانات الفريدة',
      },
    });
    return;
  }

  if (err instanceof ForeignKeyConstraintError) {
    logger.warn({ ...reqMeta, err }, 'Database foreign key constraint violation');
    res.status(400).json({
      success: false,
      error: {
        code: ErrorCodes.VALIDATION_ERROR,
        message: 'المرجع المرتبط بالسجل غير موجود أو لا يمكن تعديله لارتباطه بسجلات أخرى',
      },
    });
    return;
  }

  if (err instanceof SequelizeValidationError) {
    logger.warn({ ...reqMeta, err }, 'Sequelize validation error');
    res.status(400).json({
      success: false,
      error: {
        code: ErrorCodes.VALIDATION_ERROR,
        message: 'البيانات المدخلة لا تطابق قيود قاعدة البيانات',
      },
    });
    return;
  }

  logger.error({ ...reqMeta, err }, 'Unhandled server error');
  res.status(500).json({
    success: false,
    error: {
      code: ErrorCodes.INTERNAL_ERROR,
      message: 'حدث خطأ داخلي غير متوقع في الخادم',
    },
  });
}
