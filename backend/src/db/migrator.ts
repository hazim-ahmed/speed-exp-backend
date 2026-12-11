import path from 'path';
import { Sequelize } from 'sequelize';
import { Umzug, SequelizeStorage } from 'umzug';
import { logger } from '../config/logger';

export function createMigrator(sequelizeInstance: Sequelize): Umzug<Record<string, unknown>> {
  const migrationsGlob = path.join(__dirname, 'migrations', '*.{ts,js}').replace(/\\/g, '/');

  return new Umzug({
    migrations: {
      glob: migrationsGlob,
      resolve: ({ name, path: filePath, context }) => {
        // eslint-disable-next-line @typescript-eslint/no-require-imports
        const migration = require(filePath!);
        return {
          name,
          up: async () => migration.up(sequelizeInstance.getQueryInterface(), context),
          down: async () => migration.down(sequelizeInstance.getQueryInterface(), context),
        };
      },
    },
    context: {},
    storage: new SequelizeStorage({ sequelize: sequelizeInstance }),
    logger: {
      info: (msg) => logger.info(msg),
      warn: (msg) => logger.warn(msg),
      error: (msg) => logger.error(msg),
      debug: (msg) => logger.debug(msg),
    },
  });
}

export async function runMigrations(sequelizeInstance: Sequelize): Promise<string[]> {
  const migrator = createMigrator(sequelizeInstance);
  const executed = await migrator.up();
  return executed.map((m) => m.name);
}

export async function undoLastMigration(sequelizeInstance: Sequelize): Promise<string[]> {
  const migrator = createMigrator(sequelizeInstance);
  const reverted = await migrator.down();
  return reverted.map((m) => m.name);
}
