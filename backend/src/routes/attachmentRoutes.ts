import { Router } from 'express';
import * as attachmentController from '../controllers/attachmentController';
import { authMiddleware, requireRole } from '../middlewares/authMiddleware';
import { singleAttachmentUpload } from '../middlewares/uploadMiddleware';
import { validate } from '../middlewares/validateMiddleware';
import { uploadAttachmentSchema } from '../validators/attachmentValidators';
import { idParamSchema } from '../validators/common';

const router = Router();
router.use(authMiddleware);

router.post(
  '/',
  requireRole('admin', 'treasury', 'supervisor'),
  singleAttachmentUpload('file'),
  validate({ body: uploadAttachmentSchema }),
  attachmentController.uploadAttachment,
);
router.get(
  '/:id/download',
  requireRole('admin', 'treasury', 'board_member', 'supervisor'),
  validate({ params: idParamSchema }),
  attachmentController.downloadAttachment,
);

export default router;
