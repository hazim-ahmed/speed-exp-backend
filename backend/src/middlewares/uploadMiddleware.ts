import { NextFunction, Request, Response } from 'express';
import multer from 'multer';
import { config } from '../config/env';
import { AppError } from '../errors/AppError';
import { ErrorCodes } from '../errors/errorCodes';

export const ALLOWED_MIME_TYPES = new Set([
  'application/pdf',
  'image/jpeg',
  'image/png',
  'image/webp',
]);

const upload = multer({
  storage: multer.memoryStorage(),
  limits: {
    fileSize: config.storage.maxUploadBytes,
    files: 1,
  },
  fileFilter: (_req, file, cb) => {
    if (!ALLOWED_MIME_TYPES.has(file.mimetype)) {
      cb(
        new AppError(
          400,
          ErrorCodes.UNSUPPORTED_FILE_TYPE,
          'نوع الملف غير مدعوم. الأنواع المسموحة: PDF, JPG, PNG, WEBP',
        ),
      );
      return;
    }
    cb(null, true);
  },
});

export function singleAttachmentUpload(fieldName = 'file') {
  return (req: Request, res: Response, next: NextFunction): void => {
    upload.single(fieldName)(req, res, (err) => {
      if (err) {
        next(err);
        return;
      }
      next();
    });
  };
}
