import { Request, Response } from 'express';
import * as orderService from '../services/orderService';
import { extractIdempotencyKey } from '../utils/idempotency';

function actorFromReq(req: Request): orderService.OrderActor {
  return {
    id: req.user!.id,
    role: req.user!.role,
    contractorId: req.user!.contractorId ?? null,
    companyId: req.user!.companyId,
  };
}

export async function listMyProjects(req: Request, res: Response): Promise<void> {
  const projects = await orderService.listMyContractorProjects(
    req.user!.contractorId ?? null,
    req.user!.companyId,
  );
  res.json({ success: true, data: projects });
}

export async function listOrders(req: Request, res: Response): Promise<void> {
  const q = ((req as Request & { validatedQuery?: Record<string, unknown> }).validatedQuery ??
    req.query) as {
    status?: string;
    procurementStatus?: string;
    projectId?: number;
    contractorId?: number;
  };
  const orders = await orderService.listOrders(q, actorFromReq(req));
  res.json({ success: true, data: orders });
}

export async function getOrder(req: Request, res: Response): Promise<void> {
  const order = await orderService.getOrderById(Number(req.params.id), undefined, actorFromReq(req));
  res.json({ success: true, data: order });
}

export async function createOrder(req: Request, res: Response): Promise<void> {
  const idempotencyKey = extractIdempotencyKey(req);
  const result = await orderService.createOrderIdempotent(
    actorFromReq(req),
    req.body,
    idempotencyKey,
  );
  if (result.replayed) {
    res.setHeader('X-Idempotent-Replay', 'true');
  }
  res.status(result.statusCode).json({ success: true, data: result.data });
}

export async function updateOrder(req: Request, res: Response): Promise<void> {
  const order = await orderService.updateOrder(Number(req.params.id), actorFromReq(req), req.body);
  res.json({ success: true, data: order });
}

export async function approveOrder(req: Request, res: Response): Promise<void> {
  const order = await orderService.approveOrder(Number(req.params.id), actorFromReq(req), req.body);
  res.json({ success: true, data: order });
}

export async function rejectOrder(req: Request, res: Response): Promise<void> {
  const order = await orderService.rejectOrder(
    Number(req.params.id),
    actorFromReq(req),
    req.body.reason,
  );
  res.json({ success: true, data: order });
}

export async function deliverOrder(req: Request, res: Response): Promise<void> {
  const order = await orderService.deliverOrder(
    Number(req.params.id),
    actorFromReq(req),
    req.body,
  );
  res.json({ success: true, data: order });
}

export async function updateProcurement(req: Request, res: Response): Promise<void> {
  const order = await orderService.updateOrderProcurement(
    Number(req.params.id),
    actorFromReq(req),
    req.body,
  );
  res.json({ success: true, data: order });
}

export async function cancelOrder(req: Request, res: Response): Promise<void> {
  const order = await orderService.cancelOrder(
    Number(req.params.id),
    actorFromReq(req),
    req.body?.reason,
  );
  res.json({ success: true, data: order });
}

export async function deleteOrder(req: Request, res: Response): Promise<void> {
  const result = await orderService.safeDeleteOrder(
    Number(req.params.id),
    actorFromReq(req),
    req.body?.reason,
  );
  res.json({ success: true, data: result });
}
