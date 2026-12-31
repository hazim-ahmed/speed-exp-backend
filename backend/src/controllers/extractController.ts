import { Request, Response } from 'express';
import * as extractService from '../services/extractService';
import * as pdfService from '../services/pdfService';

export async function createExtract(req: Request, res: Response): Promise<void> {
  const extract = await extractService.createExtract(
    req.user!.id,
    req.body,
    req.user!.role,
    req.user!.companyId,
  );
  res.status(201).json({ success: true, data: extract });
}

export async function listExtracts(req: Request, res: Response): Promise<void> {
  const q = ((req as Request & { validatedQuery?: Record<string, unknown> }).validatedQuery ??
    req.query) as extractService.ListExtractsFilters;
  const extracts = await extractService.listExtracts(q, {
    id: req.user!.id,
    role: req.user!.role,
    companyId: req.user!.companyId,
  });
  res.json({ success: true, data: extracts });
}

export async function getExtract(req: Request, res: Response): Promise<void> {
  const extract = await extractService.getExtractById(Number(req.params.id), undefined, {
    id: req.user!.id,
    role: req.user!.role,
    companyId: req.user!.companyId,
  });
  res.json({ success: true, data: extract });
}

export async function cancelExtract(req: Request, res: Response): Promise<void> {
  const extract = await extractService.cancelExtract(
    Number(req.params.id),
    { id: req.user!.id, role: req.user!.role, companyId: req.user!.companyId },
    req.body?.reason,
  );
  res.json({ success: true, data: extract });
}

export async function rejectExtract(req: Request, res: Response): Promise<void> {
  const extract = await extractService.rejectExtract(
    Number(req.params.id),
    { id: req.user!.id, role: req.user!.role, companyId: req.user!.companyId },
    req.body.reason,
  );
  res.json({ success: true, data: extract });
}

export async function printExtractPdf(req: Request, res: Response): Promise<void> {
  const { pdfBuffer, extractNo } = await pdfService.renderExtractPdf(
    Number(req.params.id),
    { id: req.user!.id, role: req.user!.role, companyId: req.user!.companyId },
  );
  res.setHeader('Content-Type', 'application/pdf');
  res.setHeader('Content-Disposition', `inline; filename="extract-${extractNo}.pdf"`);
  res.send(pdfBuffer);
}

export async function printExtractHtml(req: Request, res: Response): Promise<void> {
  const { html } = await pdfService.renderExtractHtml(
    Number(req.params.id),
    { id: req.user!.id, role: req.user!.role, companyId: req.user!.companyId },
  );
  res.setHeader('Content-Type', 'text/html; charset=utf-8');
  res.send(html);
}

export async function deleteExtract(req: Request, res: Response): Promise<void> {
  const result = await extractService.safeDeleteExtract(
    Number(req.params.id),
    { id: req.user!.id, role: req.user!.role, companyId: req.user!.companyId },
    req.body?.reason,
  );
  res.json({ success: true, data: result });
}
