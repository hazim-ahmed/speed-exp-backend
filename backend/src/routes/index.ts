import { Router } from 'express';
import attachmentRoutes from './attachmentRoutes';
import authRoutes from './authRoutes';
import bankRoutes from './bankRoutes';
import chequeRoutes from './chequeRoutes';
import contractorAccountRoutes from './contractorAccountRoutes';
import contractorRoutes from './contractorRoutes';
import custodyRoutes from './custodyRoutes';
import expenseCategoryRoutes from './expenseCategoryRoutes';
import extractRoutes from './extractRoutes';
import healthRoutes from './healthRoutes';
import journalRoutes from './journalRoutes';
import notificationRoutes from './notificationRoutes';
import projectRoutes from './projectRoutes';
import reportRoutes from './reportRoutes';
import userRoutes from './userRoutes';
import voucherRoutes from './voucherRoutes';

const router = Router();

router.use('/health', healthRoutes);
router.use('/auth', authRoutes);
router.use('/projects', projectRoutes);
router.use('/expense-categories', expenseCategoryRoutes);
router.use('/contractors', contractorRoutes);
router.use('/contractor-accounts', contractorAccountRoutes);
router.use('/extracts', extractRoutes);
router.use('/custody', custodyRoutes);
router.use('/bank-accounts', bankRoutes);
router.use('/cheques', chequeRoutes);
router.use('/attachments', attachmentRoutes);
router.use('/vouchers', voucherRoutes);
router.use('/reports', reportRoutes);
router.use('/journals', journalRoutes);
router.use('/notifications', notificationRoutes);
router.use('/users', userRoutes);

export default router;
