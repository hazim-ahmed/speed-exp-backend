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

  return new Sequelize(dbCfg.name, dbCfg.user, dbCfg.password, {
    host: dbCfg.host,
    port: dbCfg.port,
    dialect: 'postgres',
    logging: (sql) => {
      if (config.nodeEnv === 'development' && process.env.SQL_LOG === 'true') {
        logger.debug({ sql }, 'Sequelize SQL');
      }
    },
    dialectOptions: dbCfg.ssl
      ? {
          ssl: {
            require: true,
            rejectUnauthorized: false,
          },
        }
      : undefined,
    pool: {
      max: 15,
      min: 0,
      acquire: 30000,
      idle: 10000,
    },
    define: {
      underscored: true,
    },
  });
}

export const sequelize = createSequelizeInstance();
