import { Request, Response } from 'express';
import * as pdfService from '../services/pdfService';
import * as voucherService from '../services/voucherService';
import { extractIdempotencyKey } from '../utils/idempotency';

export async function createDraftVoucher(req: Request, res: Response): Promise<void> {
  const idempotencyKey = extractIdempotencyKey(req);
  const result = await voucherService.createDraftVoucherIdempotent(
    req.user!.id,
    { ...req.body, companyId: req.user!.companyId },
    idempotencyKey,
  );
  if (result.replayed) {
    res.setHeader('X-Idempotent-Replay', 'true');
  }
  res.status(result.statusCode).json({ success: true, data: result.data });
}

export async function updateDraftVoucher(req: Request, res: Response): Promise<void> {
  const voucher = await voucherService.updateDraftVoucher(
    Number(req.params.id),
    req.user!.id,
    { ...req.body, companyId: req.user!.companyId },
    req.user!.role,
  );
  res.json({ success: true, data: voucher });
}

export async function cancelDraftVoucher(req: Request, res: Response): Promise<void> {
  const voucher = await voucherService.cancelDraftVoucher(
    Number(req.params.id),
    req.user!.id,
    req.body?.reason,
    req.user!.role,
    req.user!.companyId,
  );
  res.json({ success: true, data: voucher });
}

export async function confirmVoucher(req: Request, res: Response): Promise<void> {
  const result = await voucherService.confirmVoucher(
    Number(req.params.id),
    req.user!.id,
    req.body,
    req.user!.role,
    req.user!.companyId,
  );
  res.json({ success: true, data: result.voucher, idempotent: result.idempotent });
}

export async function correctVoucher(req: Request, res: Response): Promise<void> {
  const result = await voucherService.correctVoucher(
    Number(req.params.id),
    req.user!.id,
    req.body,
    req.user!.companyId,
  );
  res.status(201).json({ success: true, data: result });
}

export async function getVoucher(req: Request, res: Response): Promise<void> {
  const voucher = await voucherService.getVoucherById(Number(req.params.id), undefined, {
    id: req.user!.id,
    role: req.user!.role,
    companyId: req.user!.companyId,
  });
  res.json({ success: true, data: voucher });
}

export async function listVouchers(req: Request, res: Response): Promise<void> {
  const q = ((req as Request & { validatedQuery?: Record<string, unknown> }).validatedQuery ??
    req.query) as Parameters<typeof voucherService.listVouchers>[0];
  const actor = {
    id: req.user!.id,
    role: req.user!.role,
    companyId: req.user!.companyId,
  };
  if (q.page !== undefined) {
    const result = await voucherService.listVouchersPaginated(q, actor);
    res.json({ success: true, data: result.items, meta: result.meta });
    return;
  }
  const vouchers = await voucherService.listVouchers(q, actor);
  res.json({ success: true, data: vouchers });
}

export async function printCashVoucherPdf(req: Request, res: Response): Promise<void> {
  const voucherId = Number(req.params.id);
  await voucherService.getVoucherById(voucherId, undefined, {
    id: req.user!.id,
    role: req.user!.role,
    companyId: req.user!.companyId,
  });
  const { pdfBuffer, voucherNo } = await pdfService.renderCashVoucherPdf(
    voucherId,
    req.user!.id,
  );
  res.setHeader('Content-Type', 'application/pdf');
  res.setHeader('Content-Disposition', `inline; filename="voucher-${voucherNo}.pdf"`);
  res.send(pdfBuffer);
}

export async function printCashVoucherHtml(req: Request, res: Response): Promise<void> {
  const voucherId = Number(req.params.id);
  await voucherService.getVoucherById(voucherId, undefined, {
    id: req.user!.id,
    role: req.user!.role,
    companyId: req.user!.companyId,
  });
  const { html } = await pdfService.renderCashVoucherHtml(
    voucherId,
    req.user!.id,
  );
  res.setHeader('Content-Type', 'text/html; charset=utf-8');
  res.send(html);
}

export async function deleteVoucher(req: Request, res: Response): Promise<void> {
  const result = await voucherService.safeDeleteVoucher(
    Number(req.params.id),
    req.user!.id,
    req.body?.reason,
    req.user!.companyId,
  );
  res.json({ success: true, data: result });
}
