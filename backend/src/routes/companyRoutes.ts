import { Router } from 'express';
import * as companyController from '../controllers/companyController';
import { authMiddleware, requireRole } from '../middlewares/authMiddleware';
import { validate } from '../middlewares/validateMiddleware';
import { idParamSchema } from '../validators/common';
import { setDefaultCompanySchema, updateCompanySchema } from '../validators/companyValidators';

const router = Router();
router.use(authMiddleware);
router.get('/', companyController.listCompanies);
router.patch(
  '/default',
  validate({ body: setDefaultCompanySchema }, { skipCompanyMatch: true }),
  companyController.setDefaultCompany,
);
router.patch(
  '/:id',
  requireRole('admin'),
  validate({ params: idParamSchema, body: updateCompanySchema }),
  companyController.updateCompany,
);
export default router;
