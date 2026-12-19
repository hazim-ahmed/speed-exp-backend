import { sequelize } from './config/database';
import { config } from './config/env';
import { logger } from './config/logger';
import { initModels } from './models';
import { runOneTimeOperationalResetIfConfigured } from './db/resetOperationalData';
import { createApp } from './app';

async function start(): Promise<void> {
  initModels(sequelize);
  await sequelize.authenticate();
  logger.info('PostgreSQL connection established');

  await runOneTimeOperationalResetIfConfigured();

  const app = createApp();
  app.listen(config.port, () => {
    logger.info({ port: config.port, env: config.nodeEnv }, 'Speed-Exp backend server listening');
  });
}

start().catch((err) => {
  logger.error({ err }, 'Failed to start server');
  process.exit(1);
});
