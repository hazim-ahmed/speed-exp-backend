import dotenv from 'dotenv';
import path from 'path';

dotenv.config({ path: path.resolve(process.cwd(), '.env') });

export interface AppConfig {
  nodeEnv: string;
  port: number;
  companyName: string;
  db: {
    host: string;
    port: number;
    name: string;
    user: string;
    password: string;
    ssl: boolean;
  };
  jwt: {
    secret: string;
    expiresIn: string;
  };
  storage: {
    dir: string;
    maxUploadBytes: number;
  };
  redisUrl?: string;
  chromiumPath?: string;
}

export function loadConfig(): AppConfig {
  const isTest = process.env.NODE_ENV === 'test';
  const host = (isTest ? process.env.TEST_DB_HOST : process.env.DB_HOST) || 'localhost';
  const port = Number((isTest ? process.env.TEST_DB_PORT : process.env.DB_PORT) || 5432);
  const name = (isTest ? process.env.TEST_DB_NAME : process.env.DB_NAME) || (isTest ? 'speed_exp_test' : 'speed_exp');
  const user = (isTest ? process.env.TEST_DB_USER : process.env.DB_USER) || 'postgres';
  const password = (isTest ? process.env.TEST_DB_PASSWORD : process.env.DB_PASSWORD) || 'postgres';

  return {
    nodeEnv: process.env.NODE_ENV || 'development',
    port: Number(process.env.PORT || 3000),
    companyName: process.env.COMPANY_NAME || 'شركة المقاولات الحديثة',
    db: {
      host,
      port,
      name,
      user,
      password,
      ssl: process.env.DB_SSL === 'true',
    },
    jwt: {
      secret: process.env.JWT_SECRET || 'dev_only_insecure_secret_change_in_production_32chars',
      expiresIn: process.env.JWT_EXPIRES_IN || '12h',
    },
    storage: {
      dir: path.resolve(process.cwd(), process.env.STORAGE_DIR || './storage/attachments'),
      maxUploadBytes: Number(process.env.MAX_UPLOAD_BYTES || 10 * 1024 * 1024),
    },
    redisUrl: process.env.REDIS_URL || undefined,
    chromiumPath: process.env.CHROMIUM_PATH || undefined,
  };
}

export const config = loadConfig();
