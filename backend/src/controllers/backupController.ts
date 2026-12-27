import { Request, Response } from 'express';
import { logger } from '../config/logger';
import * as backupService from '../services/backupService';
import { assertCronAuthorized, withCronLock } from '../utils/cronAuth';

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
  const { filename, payloadJson, checksumSha256 } =
    await backupService.getDatabaseBackupDownload(id, req.user?.id);
  res.setHeader('Content-Type', 'application/json; charset=utf-8');
  res.setHeader('Content-Disposition', `attachment; filename="${filename}"`);
  res.setHeader('X-Backup-Checksum-Sha256', checksumSha256);
  res.send(payloadJson);
}

export async function runCronBackup(req: Request, res: Response): Promise<void> {
  assertCronAuthorized(req, 'backup', 'غير مصرح بتشغيل النسخ الاحتياطي التلقائي');
  logger.info({ jobName: 'backup', ip: req.ip }, 'Running scheduled database backup');

  const data = await withCronLock('backup', () =>
    backupService.createDatabaseBackup({
      backupType: 'scheduled',
      createdByUserId: null,
    }),
  );
  res.status(201).json({ success: true, data });
}
