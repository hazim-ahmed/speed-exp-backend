import { Request, Response } from 'express';
import * as auditService from '../services/auditService';

export async function listAuditEvents(req: Request, res: Response): Promise<void> {
  const { entityType, action, actorUserId, q, page, limit } = req.query as Record<
    string,
    string | undefined
  >;
  const result = await auditService.listAuditEvents({
    entityType,
    action,
    actorUserId: actorUserId ? Number(actorUserId) : undefined,
    q,
    page: page ? Number(page) : 1,
    limit: limit ? Number(limit) : 30,
    companyId: req.user!.companyId,
  });
  res.json({ success: true, data: result.items, meta: result.meta });
}
