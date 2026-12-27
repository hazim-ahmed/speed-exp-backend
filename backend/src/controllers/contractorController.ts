import { Request, Response } from 'express';
import * as contractorService from '../services/contractorService';
import * as pdfService from '../services/pdfService';
import { assertSupervisorProjectAccess } from '../services/supervisorScopeService';

export async function createContractor(req: Request, res: Response): Promise<void> {
  const contractor = await contractorService.createContractor(req.body, req.user!.companyId);
  res.status(201).json({ success: true, data: contractor });
}

export async function listContractors(req: Request, res: Response): Promise<void> {
  const list = await contractorService.listContractors(req.user, req.user!.companyId);
  res.json({ success: true, data: list });
}

export async function getContractor(req: Request, res: Response): Promise<void> {
  const result = await contractorService.getContractorWithSummary(
    Number(req.params.id),
    req.user,
    req.user!.companyId,
  );
  res.json({ success: true, data: result });
}

export async function updateContractor(req: Request, res: Response): Promise<void> {
  const contractor = await contractorService.updateContractor(
    Number(req.params.id),
    req.body,
    req.user!.companyId,
  );
  res.json({ success: true, data: contractor });
}

export async function createContractorAccount(req: Request, res: Response): Promise<void> {
  const account = await contractorService.createContractorProjectAccount(
    req.body,
    req.user!.companyId,
  );
  res.status(201).json({ success: true, data: account });
}

export async function getContractorAccountStatement(req: Request, res: Response): Promise<void> {
  const asOfDate = typeof req.query.asOfDate === 'string' ? req.query.asOfDate : undefined;
  const statement = await contractorService.computeContractorAccountStatement(
    Number(req.params.id),
    { asOfDate },
  );
  await assertSupervisorProjectAccess(req.user, statement.projectId);
  res.json({ success: true, data: statement });
}

export async function printContractorAccountPdf(req: Request, res: Response): Promise<void> {
  const asOfDate = typeof req.query.asOfDate === 'string' ? req.query.asOfDate : undefined;
  const statement = await contractorService.computeContractorAccountStatement(
    Number(req.params.id),
    { asOfDate },
  );
  await assertSupervisorProjectAccess(req.user, statement.projectId);
  const { pdfBuffer, filename } = await pdfService.renderContractorStatementPdf(
    Number(req.params.id),
    asOfDate,
  );
  res.setHeader('Content-Type', 'application/pdf');
  res.setHeader('Content-Disposition', `inline; filename="${filename}"`);
  res.send(pdfBuffer);
}

export async function printContractorAccountHtml(req: Request, res: Response): Promise<void> {
  const asOfDate = typeof req.query.asOfDate === 'string' ? req.query.asOfDate : undefined;
  const statement = await contractorService.computeContractorAccountStatement(
    Number(req.params.id),
    { asOfDate },
  );
  await assertSupervisorProjectAccess(req.user, statement.projectId);
  const { html } = await pdfService.renderContractorStatementHtml(
    Number(req.params.id),
    asOfDate,
  );
  res.setHeader('Content-Type', 'text/html; charset=utf-8');
  res.send(html);
}

export async function addContractorAccountAdjustment(req: Request, res: Response): Promise<void> {
  const result = await contractorService.addContractorAccountAdjustment(
    Number(req.params.id),
    req.user!.id,
    req.body,
  );
  res.status(201).json({ success: true, data: result });
}
