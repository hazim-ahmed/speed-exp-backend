import crypto from 'crypto';
import fs from 'fs/promises';
import path from 'path';
import { config } from '../config/env';
import { AppError } from '../errors/AppError';
import { ErrorCodes } from '../errors/errorCodes';
import { Attachment, ChequeEvent, Voucher } from '../models';

const MIME_TO_EXT: Record<string, string> = {
  'application/pdf': '.pdf',
  'image/jpeg': '.jpg',
  'image/png': '.png',
  'image/webp': '.webp',
};

function matchesMagicBytes(buffer: Buffer, mimeType: string): boolean {
  if (buffer.length < 4) return false;
  if (mimeType === 'application/pdf') {
    return buffer.subarray(0, 4).toString('ascii') === '%PDF';
  }
  if (mimeType === 'image/png') {
    return (
      buffer[0] === 0x89 &&
      buffer[1] === 0x50 &&
      buffer[2] === 0x4e &&
      buffer[3] === 0x47
    );
  }
  if (mimeType === 'image/jpeg') {
    return buffer[0] === 0xff && buffer[1] === 0xd8 && buffer[2] === 0xff;
  }
  if (mimeType === 'image/webp') {
    return (
      buffer.length >= 12 &&
      buffer.subarray(0, 4).toString('ascii') === 'RIFF' &&
      buffer.subarray(8, 12).toString('ascii') === 'WEBP'
    );
  }
  return false;
}

export async function uploadAttachment(input: {
  file: Express.Multer.File;
  voucherId?: number | null;
  chequeEventId?: number | null;
  attachmentType: string;
  uploadedBy: number;
}) {
  if (!input.voucherId && !input.chequeEventId) {
    throw AppError.badRequest(
      ErrorCodes.VALIDATION_ERROR,
      'يجب ربط المرفق بسند أو بحدث شيك على الأقل',
    );
  }

  const ext = MIME_TO_EXT[input.file.mimetype];
  if (!ext || !matchesMagicBytes(input.file.buffer, input.file.mimetype)) {
    throw AppError.badRequest(
      ErrorCodes.UNSUPPORTED_FILE_TYPE,
      'محتوى الملف لا يطابق نوع ملف مسموح (PDF, JPG, PNG, WEBP)',
    );
  }

  if (input.voucherId) {
    const voucher = await Voucher.findByPk(input.voucherId);
    if (!voucher) {
      throw AppError.notFound('السند المحدد غير موجود');
    }
  }
  if (input.chequeEventId) {
    const ev = await ChequeEvent.findByPk(input.chequeEventId);
    if (!ev) {
      throw AppError.notFound('حدث الشيك المحدد غير موجود');
    }
  }

  await fs.mkdir(config.storage.dir, { recursive: true });
  const storageKey = `${crypto.randomUUID()}${ext}`;
  const targetPath = path.join(config.storage.dir, storageKey);

  await fs.writeFile(targetPath, input.file.buffer);

  try {
    return await Attachment.create({
      voucher_id: input.voucherId ?? null,
      cheque_event_id: input.chequeEventId ?? null,
      attachment_type: input.attachmentType,
      original_name: path.basename(input.file.originalname).slice(0, 255),
      storage_key: storageKey,
      mime_type: input.file.mimetype,
      size_bytes: input.file.size,
      uploaded_by: input.uploadedBy,
    });
  } catch (err) {
    // Compensate for disk write if metadata persistence fails so no orphan file remains.
    await fs.unlink(targetPath).catch(() => {});
    throw err;
  }
}

export async function getAttachmentForDownload(attachmentId: number) {
  const attachment = await Attachment.findByPk(attachmentId);
  if (!attachment) {
    throw AppError.notFound('المرفق غير موجود');
  }

  const resolvedDir = path.resolve(config.storage.dir);
  const filePath = path.resolve(resolvedDir, attachment.storage_key);
  if (!filePath.startsWith(resolvedDir + path.sep)) {
    throw AppError.forbidden('مسار الملف غير صالح');
  }

  try {
    await fs.access(filePath);
  } catch {
    throw AppError.notFound('ملف المرفق غير موجود في المخزن الخاص');
  }

  return { attachment, filePath };
}
