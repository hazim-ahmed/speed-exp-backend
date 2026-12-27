import { Request, Response } from 'express';
import { logger } from '../config/logger';
import * as alertService from '../services/alertService';
import { assertCronAuthorized, withCronLock } from '../utils/cronAuth';

export async function runManualAlerts(_req: Request, res: Response): Promise<void> {
  const data = await alertService.runDueAlertsCheck();
  res.json({ success: true, data });
}

export async function runCronAlerts(req: Request, res: Response): Promise<void> {
  assertCronAuthorized(req, 'alerts', 'غير مصرح بتشغيل فحص التنبيهات التلقائي');
  logger.info({ jobName: 'alerts', ip: req.ip }, 'Running scheduled due alerts check');
  const data = await withCronLock('alerts', () => alertService.runDueAlertsCheck());
  res.json({ success: true, data });
}
