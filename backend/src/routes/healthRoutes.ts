import { Request, Response, Router } from 'express';
import { sequelize } from '../config/database';

const router = Router();

router.get('/', async (_req: Request, res: Response) => {
  await sequelize.authenticate();
  res.json({
    success: true,
    data: {
      status: 'ok',
      timestamp: new Date().toISOString(),
    },
  });
});

export default router;
