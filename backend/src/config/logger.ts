import pino from 'pino';
import { config } from './env';

export const logger = pino({
  level: config.nodeEnv === 'test' ? 'silent' : process.env.LOG_LEVEL || 'info',
  base: { service: 'speed-exp-backend' },
});
