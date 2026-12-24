import crypto from 'crypto';
import fs from 'fs/promises';
import path from 'path';
import { config } from '../config/env';
import { AppError } from '../errors/AppError';
import { ErrorCodes } from '../errors/errorCodes';
import {
  Attachment,
  ChequeEvent,
  ContractorExtract,
  ContractorProjectAccount,
  Voucher,
} from '../models';
import { assertSupervisorProjectAccess } from './supervisorScopeService';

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

async function assertExtractAttachmentAccess(
  extractId: number,
  actor?: { id: number; role?: string },
): Promise<ContractorExtract> {
  const extract = await ContractorExtract.findByPk(extractId, {
    include: [
      {
        model: ContractorProjectAccount,
        as: 'contractorAccount',
        attributes: ['id', 'project_id'],
      },
    ],
  });
  if (!extract) {
    throw AppError.notFound('المستخلص المحدد غير موجود');
  }

  if (actor?.role === 'supervisor' && extract.supervisor_user_id !== actor.id) {
    const account = (
      extract as ContractorExtract & {
        contractorAccount?: ContractorProjectAccount | null;
      }
    ).contractorAccount;
    if (!account?.project_id) {
      throw AppError.forbidden('لا يمكنك الوصول إلى مرفقات مستخلص لمشرف آخر');
    }
    await assertSupervisorProjectAccess(
      { id: actor.id, role: 'supervisor' },
      account.project_id,
    );
  }

  return extract;
}

export async function uploadAttachment(input: {
  file: Express.Multer.File;
  voucherId?: number | null;
  chequeEventId?: number | null;
  extractId?: number | null;
  attachmentType: string;
  uploadedBy: number;
  actorRole?: string;
}) {
  if (!input.voucherId && !input.chequeEventId && !input.extractId) {
    throw AppError.badRequest(
      ErrorCodes.VALIDATION_ERROR,
      'يجب ربط المرفق بسند أو بحدث شيك أو بمستخلص على الأقل',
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
  if (input.extractId) {
    await assertExtractAttachmentAccess(input.extractId, {
      id: input.uploadedBy,
      role: input.actorRole,
    });
  }

  const storageKey = `${crypto.randomUUID()}${ext}`;
  const isVercel = process.env.VERCEL === '1';
  const targetPath = path.join(config.storage.dir, storageKey);

  if (!isVercel) {
    await fs.mkdir(config.storage.dir, { recursive: true });
    await fs.writeFile(targetPath, input.file.buffer);
  }

  try {
    const created = await Attachment.create({
      voucher_id: input.voucherId ?? null,
      cheque_event_id: input.chequeEventId ?? null,
      extract_id: input.extractId ?? null,
      attachment_type: input.attachmentType,
      original_name: path.basename(input.file.originalname).slice(0, 255),
      storage_key: storageKey,
      mime_type: input.file.mimetype,
      size_bytes: input.file.size,
      file_data: input.file.buffer,
      uploaded_by: input.uploadedBy,
    });
    created.setDataValue('file_data', null);
    return created;
  } catch (err) {
    if (!isVercel) {
      await fs.unlink(targetPath).catch(() => {});
    }
    throw err;
  }
}

export async function getAttachmentForDownload(
  attachmentId: number,
  actor?: { id: number; role?: string },
): Promise<{ attachment: Attachment; filePath?: string; buffer?: Buffer }> {
  const attachment = await Attachment.findByPk(attachmentId, {
    attributes: { include: ['file_data'] },
  });
  if (!attachment) {
    throw AppError.notFound('المرفق غير موجود');
  }

  if (attachment.extract_id && actor?.role === 'supervisor') {
    await assertExtractAttachmentAccess(attachment.extract_id, actor);
  }

  if (attachment.file_data && attachment.file_data.length > 0) {
    return { attachment, buffer: Buffer.from(attachment.file_data) };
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
