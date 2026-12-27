import { Request, Response } from 'express';
import * as journalService from '../services/journalService';

export async function getDailyJournal(req: Request, res: Response): Promise<void> {
  const q = ((req as Request & { validatedQuery?: Record<string, unknown> }).validatedQuery ??
    req.query) as journalService.DailyJournalFilters;
  const journal = await journalService.getDailyJournal(req.user!.id, q, req.user!.companyId);
  res.json({ success: true, data: journal });
}
