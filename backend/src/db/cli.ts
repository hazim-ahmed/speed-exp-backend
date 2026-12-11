import { sequelize } from '../config/database';
import { createMigrator } from './migrator';

async function main(): Promise<void> {
  const command = process.argv[2] || 'up';
  const migrator = createMigrator(sequelize);

  try {
    await sequelize.authenticate();
    if (command === 'up') {
      const executed = await migrator.up();
      console.log('Executed migrations:', executed.map((m) => m.name));
    } else if (command === 'down') {
      const reverted = await migrator.down();
      console.log('Reverted migrations:', reverted.map((m) => m.name));
    } else if (command === 'status') {
      const [executed, pending] = await Promise.all([migrator.executed(), migrator.pending()]);
      console.log('Executed:', executed.map((m) => m.name));
      console.log('Pending:', pending.map((m) => m.name));
    } else {
      throw new Error(`Unknown migration command: ${command}`);
    }
  } finally {
    await sequelize.close();
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
