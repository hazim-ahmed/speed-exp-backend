import type { IncomingMessage, ServerResponse } from 'http';
import { createApp } from '../src/app';
import { sequelize } from '../src/config/database';
import { initModels } from '../src/models';

const app = createApp();
let readyPromise: Promise<void> | null = null;

function ensureReady(): Promise<void> {
  if (!readyPromise) {
    readyPromise = (async () => {
      initModels(sequelize);
      await sequelize.authenticate();
    })().catch((err) => {
      readyPromise = null;
      throw err;
    });
  }
  return readyPromise;
}

export default async function handler(req: IncomingMessage, res: ServerResponse): Promise<void> {
  await ensureReady();
  app(req as Parameters<typeof app>[0], res as Parameters<typeof app>[1]);
}
