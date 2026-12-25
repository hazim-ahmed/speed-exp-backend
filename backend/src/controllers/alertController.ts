import { Request, Response } from 'express';
import { config } from '../config/env';
import { AppError } from '../errors/AppError';
import * as alertService from '../services/alertService';

export async function runManualAlerts(_req: Request, res: Response): Promise<void> {
  const data = await alertService.runDueAlertsCheck();
  res.json({ success: true, data });
}

export async function runCronAlerts(req: Request, res: Response): Promise<void> {
  const secret = config.cronSecret;
  if (secret) {
    const authHeader = req.get('authorization') ?? '';
    const xCronSecret = req.get('x-cron-secret') ?? '';
    const bearer = authHeader.startsWith('Bearer ') ? authHeader.slice(7).trim() : '';
    if (bearer !== secret && xCronSecret !== secret) {
      throw AppError.unauthorized('غير مصرح بتشغيل فحص التنبيهات التلقائي');
    }
  }
  const data = await alertService.runDueAlertsCheck();
  res.json({ success: true, data });
}
