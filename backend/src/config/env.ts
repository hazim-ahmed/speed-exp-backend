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
  corsOrigins: string[];
  trustProxy: boolean | number | string;
  enableOpenApiDocs: boolean;
  authRateLimit: {
    windowMs: number;
    maxAttempts: number;
  };
  openExtractReviewThreshold: string;
  firebaseServiceAccountJson?: string;
  vapid: {
    publicKey?: string;
    privateKey?: string;
    subject: string;
  };
  cronSecret?: string;
}

function parseTrustProxy(raw?: string): boolean | number | string {
  if (!raw || raw === 'false') return false;
  if (raw === 'true') return true;
  const num = Number(raw);
  if (Number.isInteger(num) && num >= 0) return num;
  return raw;
}

export function loadConfig(): AppConfig {
  const isTest = process.env.NODE_ENV === 'test';
  const host = (isTest ? process.env.TEST_DB_HOST : process.env.DB_HOST) || 'localhost';
  const port = Number(isTest ? process.env.TEST_DB_PORT || 5433 : process.env.DB_PORT || 5432);
  const name = (isTest ? process.env.TEST_DB_NAME : process.env.DB_NAME) || (isTest ? 'speed_exp_test' : 'speed_exp');
  const user = (isTest ? process.env.TEST_DB_USER : process.env.DB_USER) || 'postgres';
  const password = (isTest ? process.env.TEST_DB_PASSWORD : process.env.DB_PASSWORD) || 'postgres';

  return {
    nodeEnv: process.env.NODE_ENV || 'development',
    port: Number(process.env.PORT || 3000),
    companyName: process.env.COMPANY_NAME || 'شركة أبراج الرفاهية',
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
    corsOrigins: (process.env.CORS_ORIGINS || '')
      .split(',')
      .map((s) => s.trim())
      .filter(Boolean),
    trustProxy: parseTrustProxy(process.env.TRUST_PROXY),
    enableOpenApiDocs:
      process.env.ENABLE_OPENAPI_DOCS !== undefined
        ? process.env.ENABLE_OPENAPI_DOCS === 'true'
        : (process.env.NODE_ENV || 'development') !== 'production',
    authRateLimit: {
      windowMs: Number(process.env.AUTH_RATE_LIMIT_WINDOW_MS || 15 * 60 * 1000),
      maxAttempts: Number(process.env.AUTH_RATE_LIMIT_MAX || 10),
    },
    openExtractReviewThreshold: process.env.OPEN_EXTRACT_REVIEW_THRESHOLD || '50000.00',
    firebaseServiceAccountJson: process.env.FIREBASE_SERVICE_ACCOUNT_JSON || undefined,
    vapid: {
      publicKey: process.env.VAPID_PUBLIC_KEY?.trim() || undefined,
      privateKey: process.env.VAPID_PRIVATE_KEY?.trim() || undefined,
      subject: process.env.VAPID_SUBJECT?.trim() || 'mailto:admin@bunyan-finance.vercel.app',
    },
    cronSecret: process.env.CRON_SECRET?.trim() || undefined,
  };
}

export const config = loadConfig();
