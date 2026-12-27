import { Router } from 'express';
import * as companyController from '../controllers/companyController';
import { authMiddleware } from '../middlewares/authMiddleware';

const router = Router();
router.use(authMiddleware);
router.get('/', companyController.listCompanies);
export default router;
