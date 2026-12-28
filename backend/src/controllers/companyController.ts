import { Request, Response } from 'express';
import * as companyService from '../services/companyService';

export async function listCompanies(req: Request, res: Response): Promise<void> {
  res.json({ success: true, data: await companyService.listForUser(req.user!.id) });
}

export async function setDefaultCompany(req: Request, res: Response): Promise<void> {
  await companyService.setDefaultCompany(req.user!.id, req.body.companyId);
  res.json({ success: true, data: await companyService.listForUser(req.user!.id) });
}

export async function updateCompany(req: Request, res: Response): Promise<void> {
  const companyId = Number(req.params.id);
  await companyService.assertMembership(req.user!.id, companyId);
  await companyService.updateCompanyProfile(companyId, req.body);
  const companies = await companyService.listForUser(req.user!.id);
  res.json({ success: true, data: companies.find((company) => company.id === companyId) ?? null });
}
