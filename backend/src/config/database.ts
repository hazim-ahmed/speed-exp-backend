// @ts-expect-error @types/pg is not installed; explicit import ensures Vercel bundles pg
import pg from 'pg';
import { Sequelize } from 'sequelize';
import { config } from './env';
import { logger } from './logger';

export function createSequelizeInstance(overrideDb?: {
  host?: string;
  port?: number;
  name?: string;
  user?: string;
  password?: string;
  ssl?: boolean;
}): Sequelize {
  const dbCfg = {
    host: overrideDb?.host ?? config.db.host,
    port: overrideDb?.port ?? config.db.port,
    name: overrideDb?.name ?? config.db.name,
    user: overrideDb?.user ?? config.db.user,
    password: overrideDb?.password ?? config.db.password,
    ssl: overrideDb?.ssl ?? config.db.ssl,
  };

  const isServerless = process.env.VERCEL === '1';
  // Integration tests truncate tables. Only use TEST_DB_* in test mode.
  const databaseUrl = overrideDb || config.nodeEnv === 'test' ? undefined : process.env.DATABASE_URL?.trim();

  const commonOptions = {
    dialect: 'postgres' as const,
    dialectModule: pg,
    logging: (sql: string) => {
      if (config.nodeEnv === 'development' && process.env.SQL_LOG === 'true') {
        logger.debug({ sql }, 'Sequelize SQL');
      }
    },
    pool: {
      max: isServerless ? 5 : 15,
      min: 0,
      acquire: 30000,
      idle: 10000,
    },
    define: {
      underscored: true,
    },
  };

  if (databaseUrl) {
    const useSsl =
      config.db.ssl ||
      databaseUrl.includes('sslmode=require') ||
      databaseUrl.includes('neon.tech');
    return new Sequelize(databaseUrl, {
      ...commonOptions,
      dialectOptions: useSsl
        ? {
            ssl: {
              require: true,
              rejectUnauthorized: false,
            },
          }
        : undefined,
    });
  }

  return new Sequelize(dbCfg.name, dbCfg.user, dbCfg.password, {
    ...commonOptions,
    host: dbCfg.host,
    port: dbCfg.port,
    dialectOptions: dbCfg.ssl
      ? {
          ssl: {
            require: true,
            rejectUnauthorized: false,
          },
        }
      : undefined,
  });
}

export const sequelize = createSequelizeInstance();
