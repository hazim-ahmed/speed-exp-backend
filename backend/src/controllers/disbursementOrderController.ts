import { Request, Response } from 'express';
import { DisbursementOrderStatus } from '../models/DisbursementOrder';
import * as disbursementOrderService from '../services/disbursementOrderService';

function actorFromReq(req: Request): disbursementOrderService.DisbursementOrderActor {
  return {
    id: req.user!.id,
    role: req.user!.role,
    canCreateDisbursementOrders: Boolean(req.user!.canCreateDisbursementOrders),
    companyId: req.user!.companyId,
  };
}

export async function listDisbursementOrders(req: Request, res: Response): Promise<void> {
  const q = ((req as Request & { validatedQuery?: Record<string, unknown> }).validatedQuery ??
    req.query) as {
    status?: DisbursementOrderStatus;
    projectId?: number;
    q?: string;
  };
  const items = await disbursementOrderService.listDisbursementOrders(q, actorFromReq(req));
  res.json({ success: true, data: items });
}

export async function getDisbursementOrder(req: Request, res: Response): Promise<void> {
  const item = await disbursementOrderService.getDisbursementOrderById(
    Number(req.params.id),
    undefined,
    actorFromReq(req),
  );
  res.json({ success: true, data: item });
}

export async function createDisbursementOrder(req: Request, res: Response): Promise<void> {
  const item = await disbursementOrderService.createDisbursementOrder(
    actorFromReq(req),
    req.body,
  );
  res.status(201).json({ success: true, data: item });
}

export async function payDisbursementOrder(req: Request, res: Response): Promise<void> {
  const headerIdemKey = req.get('idempotency-key')?.trim();
  const item = await disbursementOrderService.payDisbursementOrder(
    Number(req.params.id),
    actorFromReq(req),
    {
      ...req.body,
      proof: req.file,
      idempotencyKey: headerIdemKey || req.body.idempotencyKey,
    },
  );
  res.json({ success: true, data: item });
}

export async function rejectDisbursementOrder(req: Request, res: Response): Promise<void> {
  const item = await disbursementOrderService.rejectDisbursementOrder(
    Number(req.params.id),
    actorFromReq(req),
    req.body.reason,
  );
  res.json({ success: true, data: item });
}

export async function cancelDisbursementOrder(req: Request, res: Response): Promise<void> {
  const item = await disbursementOrderService.cancelDisbursementOrder(
    Number(req.params.id),
    actorFromReq(req),
    req.body?.reason,
  );
  res.json({ success: true, data: item });
}
