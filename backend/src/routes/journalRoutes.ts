import { Router } from 'express';
import * as journalController from '../controllers/journalController';
import { authMiddleware, requireRole } from '../middlewares/authMiddleware';
import { validate } from '../middlewares/validateMiddleware';
import { dailyJournalQuerySchema } from '../validators/reportValidators';

const router = Router();
router.use(authMiddleware);

router.get(
  '/daily',
  requireRole('admin', 'treasury', 'board_member'),
  validate({ query: dailyJournalQuerySchema }),
  journalController.getDailyJournal,
);

export default router;
