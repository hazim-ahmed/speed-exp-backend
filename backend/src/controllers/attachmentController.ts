import { Request, Response } from 'express';
import { AppError } from '../errors/AppError';
import { ErrorCodes } from '../errors/errorCodes';
import * as attachmentService from '../services/attachmentService';
import { uploadAttachmentSchema } from '../validators/attachmentValidators';

export async function uploadAttachment(req: Request, res: Response): Promise<void> {
  if (!req.file) {
    throw AppError.badRequest(ErrorCodes.VALIDATION_ERROR, 'يرجى إرفاق ملف واحد');
  }

  const parsed = uploadAttachmentSchema.parse(req.body);

  const attachment = await attachmentService.uploadAttachment({
    file: req.file,
    voucherId: parsed.voucherId ?? null,
    chequeEventId: parsed.chequeEventId ?? null,
    extractId: parsed.extractId ?? null,
    attachmentType: parsed.attachmentType,
    uploadedBy: req.user!.id,
    actorRole: req.user!.role,
  });

  res.status(201).json({ success: true, data: attachment });
}

export async function downloadAttachment(req: Request, res: Response): Promise<void> {
  const { attachment, filePath, buffer } = await attachmentService.getAttachmentForDownload(
    Number(req.params.id),
    { id: req.user!.id, role: req.user!.role },
    req.user!.companyId,
  );

  res.setHeader('X-Content-Type-Options', 'nosniff');
  res.setHeader('Content-Type', attachment.mime_type);
  res.setHeader(
    'Content-Disposition',
    `attachment; filename*=UTF-8''${encodeURIComponent(attachment.original_name)}`,
  );

  if (buffer) {
    res.send(buffer);
    return;
  }

  if (!filePath) {
    throw AppError.notFound('ملف المرفق غير موجود في المخزن الخاص');
  }

  await new Promise<void>((resolve, reject) => {
    res.sendFile(filePath, { dotfiles: 'allow' }, (err) => {
      if (err) {
        if (!res.headersSent) {
          reject(err);
          return;
        }
      }
      resolve();
    });
  });
}
