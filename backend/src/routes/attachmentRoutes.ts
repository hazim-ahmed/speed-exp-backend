import { Router } from 'express';
import * as attachmentController from '../controllers/attachmentController';
import { authMiddleware } from '../middlewares/authMiddleware';
import { singleAttachmentUpload } from '../middlewares/uploadMiddleware';
import { validate } from '../middlewares/validateMiddleware';
import { uploadAttachmentSchema } from '../validators/attachmentValidators';
import { idParamSchema } from '../validators/common';

const router = Router();
router.use(authMiddleware);

router.post(
  '/',
  singleAttachmentUpload('file'),
  validate({ body: uploadAttachmentSchema }),
  attachmentController.uploadAttachment,
);
router.get('/:id/download', validate({ params: idParamSchema }), attachmentController.downloadAttachment);

export default router;
