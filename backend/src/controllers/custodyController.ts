import { Request, Response } from 'express';
import * as custodyService from '../services/custodyService';

export async function createCustody(req: Request, res: Response): Promise<void> {
  const holderUserId = req.body.holderUserId ?? req.user!.id;
  const result = await custodyService.createCustody({
    holderUserId,
    name: req.body.name,
    openedOn: req.body.openedOn,
    openingBalance: req.body.openingBalance,
    companyId: req.user!.companyId,
  });
  res.status(201).json({ success: true, data: result });
}

export async function listCustodies(req: Request, res: Response): Promise<void> {
  const result = await custodyService.listCustodies(req.user!.companyId);
  res.json({ success: true, data: result });
}

export async function getMyCustody(req: Request, res: Response): Promise<void> {
  const result = await custodyService.getMyCustody(req.user!.id, req.user!.companyId);
  res.json({ success: true, data: result });
}

export async function getCustodyStatement(req: Request, res: Response): Promise<void> {
  const q = ((req as Request & { validatedQuery?: Record<string, unknown> }).validatedQuery ??
    req.query) as { fromDate?: string; toDate?: string };
  const result = await custodyService.getCustodyStatement(Number(req.params.id), q, {
    id: req.user!.id,
    role: req.user!.role,
  });
  res.json({ success: true, data: result });
}

export async function transferCustody(req: Request, res: Response): Promise<void> {
  const result = await custodyService.transferBetweenCustodies(req.user!.id, { ...req.body, companyId: req.user!.companyId });
  res.status(201).json({ success: true, data: result });
}
