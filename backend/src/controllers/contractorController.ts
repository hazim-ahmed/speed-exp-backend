import { Request, Response } from 'express';
import * as contractorService from '../services/contractorService';

export async function createContractor(req: Request, res: Response): Promise<void> {
  const contractor = await contractorService.createContractor(req.body);
  res.status(201).json({ success: true, data: contractor });
}

export async function listContractors(_req: Request, res: Response): Promise<void> {
  const list = await contractorService.listContractors();
  res.json({ success: true, data: list });
}

export async function getContractor(req: Request, res: Response): Promise<void> {
  const result = await contractorService.getContractorWithSummary(Number(req.params.id));
  res.json({ success: true, data: result });
}

export async function updateContractor(req: Request, res: Response): Promise<void> {
  const contractor = await contractorService.updateContractor(Number(req.params.id), req.body);
  res.json({ success: true, data: contractor });
}

export async function createContractorAccount(req: Request, res: Response): Promise<void> {
  const account = await contractorService.createContractorProjectAccount(req.body);
  res.status(201).json({ success: true, data: account });
}

export async function getContractorAccountStatement(req: Request, res: Response): Promise<void> {
  const asOfDate = typeof req.query.asOfDate === 'string' ? req.query.asOfDate : undefined;
  const statement = await contractorService.computeContractorAccountStatement(
    Number(req.params.id),
    { asOfDate },
  );
  res.json({ success: true, data: statement });
}

export async function addContractorAccountAdjustment(req: Request, res: Response): Promise<void> {
  const result = await contractorService.addContractorAccountAdjustment(
    Number(req.params.id),
    req.user!.id,
    req.body,
  );
  res.status(201).json({ success: true, data: result });
}
