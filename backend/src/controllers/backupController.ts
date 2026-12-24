import { Request, Response } from 'express';
import { config } from '../config/env';
import * as backupService from '../services/backupService';
import { AppError } from '../errors/AppError';

export async function listBackups(_req: Request, res: Response): Promise<void> {
  const data = await backupService.listDatabaseBackups();
  res.json({ success: true, data });
}

export async function runManualBackup(req: Request, res: Response): Promise<void> {
  const data = await backupService.createDatabaseBackup({
    backupType: 'manual',
    createdByUserId: req.user!.id,
  });
  res.status(201).json({ success: true, data });
}

export async function downloadBackup(req: Request, res: Response): Promise<void> {
  const id = Number(req.params.id);
  const { filename, payloadJson } = await backupService.getDatabaseBackupDownload(id);
  res.setHeader('Content-Type', 'application/json; charset=utf-8');
  res.setHeader('Content-Disposition', `attachment; filename="${filename}"`);
  res.send(payloadJson);
}

export async function runCronBackup(req: Request, res: Response): Promise<void> {
  const secret = config.cronSecret;
  if (secret) {
    const authHeader = req.get('authorization') ?? '';
    const xCronSecret = req.get('x-cron-secret') ?? '';
    const bearer = authHeader.startsWith('Bearer ') ? authHeader.slice(7).trim() : '';
    if (bearer !== secret && xCronSecret !== secret) {
      throw AppError.unauthorized('غير مصرح بتشغيل النسخ الاحتياطي التلقائي');
    }
  }

  const data = await backupService.createDatabaseBackup({
    backupType: 'scheduled',
    createdByUserId: null,
  });
  res.status(201).json({ success: true, data });
}
