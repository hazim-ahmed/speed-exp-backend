import { Request, Response } from 'express';
import * as companyService from '../services/companyService';

export async function listCompanies(req: Request, res: Response): Promise<void> {
  res.json({ success: true, data: await companyService.listForUser(req.user!.id) });
}
