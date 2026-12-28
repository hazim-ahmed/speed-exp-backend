import { Request, Response } from 'express';
import * as excelReportService from '../services/excelReportService';
import * as reportService from '../services/reportService';

const XLSX_MIME =
  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

export async function createProjectRevenue(req: Request, res: Response): Promise<void> {
  const rev = await reportService.createProjectRevenue(
    Number(req.params.id),
    req.user!.id,
    req.body,
    req.user!.companyId,
  );
  res.status(201).json({ success: true, data: rev });
}

export async function listProjectRevenues(req: Request, res: Response): Promise<void> {
  const list = await reportService.listProjectRevenues(
    Number(req.params.id),
    req.user!.companyId,
  );
  res.json({ success: true, data: list });
}

export async function createProjectCostEntry(req: Request, res: Response): Promise<void> {
  const entry = await reportService.createProjectCostEntry(
    Number(req.params.id),
    req.user!.id,
    req.body,
    req.user!.companyId,
  );
  res.status(201).json({ success: true, data: entry });
}

export async function listProjectCostEntries(req: Request, res: Response): Promise<void> {
  const list = await reportService.listProjectCostEntries(
    Number(req.params.id),
    req.user!.companyId,
  );
  res.json({ success: true, data: list });
}

export async function getProjectPnl(req: Request, res: Response): Promise<void> {
  const q = ((req as Request & { validatedQuery?: Record<string, unknown> }).validatedQuery ??
    req.query) as { asOfDate?: string };
  const report = await reportService.getProjectPnlReport(
    Number(req.params.id),
    q.asOfDate,
    req.user!.companyId,
  );
  res.json({ success: true, data: report });
}

export async function getProjectCategoryBreakdownDetail(
  req: Request,
  res: Response,
): Promise<void> {
  const q = ((req as Request & { validatedQuery?: Record<string, unknown> }).validatedQuery ??
    req.query) as { asOfDate?: string };
  const data = await reportService.getProjectCategoryBreakdownDetail(
    Number(req.params.id),
    String(req.params.categoryId),
    q.asOfDate,
    req.user!.companyId,
  );
  res.json({ success: true, data });
}

export async function downloadProjectPnlExcel(req: Request, res: Response): Promise<void> {
  const q = ((req as Request & { validatedQuery?: Record<string, unknown> }).validatedQuery ??
    req.query) as { asOfDate?: string };
  const { buffer, filename } = await excelReportService.buildProjectPnlWorkbook(
    Number(req.params.id),
    q.asOfDate,
    req.user!.companyId,
  );
  res.setHeader('Content-Type', XLSX_MIME);
  res.setHeader(
    'Content-Disposition',
    `attachment; filename*=UTF-8''${encodeURIComponent(filename)}`,
  );
  res.send(buffer);
}

export async function getExpensesReport(req: Request, res: Response): Promise<void> {
  const q = ((req as Request & { validatedQuery?: Record<string, unknown> }).validatedQuery ??
    req.query) as excelReportService.ExpensesReportFilters;
  const data = await excelReportService.getExpensesReportData({
    ...q,
    companyId: req.user!.companyId,
  });
  res.json({ success: true, data });
}

export async function downloadExpensesExcel(req: Request, res: Response): Promise<void> {
  const q = ((req as Request & { validatedQuery?: Record<string, unknown> }).validatedQuery ??
    req.query) as excelReportService.ExpensesReportFilters;
  const { buffer, filename } = await excelReportService.buildExpensesWorkbook({
    ...q,
    companyId: req.user!.companyId,
  });
  res.setHeader('Content-Type', XLSX_MIME);
  res.setHeader(
    'Content-Disposition',
    `attachment; filename*=UTF-8''${encodeURIComponent(filename)}`,
  );
  res.send(buffer);
}

export async function getExecutiveOverview(req: Request, res: Response): Promise<void> {
  const q = ((req as Request & { validatedQuery?: Record<string, unknown> }).validatedQuery ??
    req.query) as { asOfDate?: string };
  const data = await reportService.getExecutiveOverview(q.asOfDate, req.user!.companyId);
  res.json({ success: true, data });
}
