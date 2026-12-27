import { Request, Response } from 'express';
import * as bankService from '../services/bankService';

export async function createBankAccount(req: Request, res: Response): Promise<void> {
  const result = await bankService.createBankAccount(req.body, req.user!.companyId);
  res.status(201).json({ success: true, data: result });
}

export async function listBankAccounts(req: Request, res: Response): Promise<void> {
  const list = await bankService.listBankAccounts(req.user!.companyId);
  res.json({ success: true, data: list });
}

export async function getBankStatement(req: Request, res: Response): Promise<void> {
  const q = ((req as Request & { validatedQuery?: Record<string, unknown> }).validatedQuery ??
    req.query) as { fromDate?: string; toDate?: string };
  const result = await bankService.getBankStatement(Number(req.params.id), q, req.user!.companyId);
  res.json({ success: true, data: result });
}
