import { Request, Response } from 'express';
import * as chequeService from '../services/chequeService';

export async function listCheques(req: Request, res: Response): Promise<void> {
  const q = ((req as Request & { validatedQuery?: Record<string, unknown> }).validatedQuery ??
    req.query) as Parameters<typeof chequeService.listCheques>[0];
  const cheques = await chequeService.listCheques({ ...q, companyId: req.user!.companyId });
  res.json({ success: true, data: cheques });
}

export async function getCheque(req: Request, res: Response): Promise<void> {
  const cheque = await chequeService.getChequeById(
    Number(req.params.id),
    undefined,
    req.user!.companyId,
  );
  res.json({ success: true, data: cheque });
}

export async function deliverCheque(req: Request, res: Response): Promise<void> {
  const result = await chequeService.deliverCheque(
    Number(req.params.id),
    req.user!.id,
    req.body,
  );
  res.json({ success: true, data: result.cheque, idempotent: result.idempotent });
}

export async function clearCheque(req: Request, res: Response): Promise<void> {
  const result = await chequeService.clearCheque(
    Number(req.params.id),
    req.user!.id,
    req.body,
  );
  res.json({ success: true, data: result.cheque, idempotent: result.idempotent });
}

export async function bounceCheque(req: Request, res: Response): Promise<void> {
  const result = await chequeService.bounceCheque(
    Number(req.params.id),
    req.user!.id,
    req.body,
  );
  res.json({ success: true, data: result.cheque, idempotent: result.idempotent });
}

export async function cancelCheque(req: Request, res: Response): Promise<void> {
  const result = await chequeService.cancelCheque(
    Number(req.params.id),
    req.user!.id,
    req.body,
  );
  res.json({ success: true, data: result.cheque, idempotent: result.idempotent });
}
