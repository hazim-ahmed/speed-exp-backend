import bcrypt from 'bcryptjs';
import { sequelize } from '../../config/database';
import { initModels, User } from '../../models';
import { runMigrations } from '../migrator';

async function seedAdmin(): Promise<void> {
  const fullName = process.env.ADMIN_FULL_NAME || 'المدير المسؤول';
  const loginName = process.env.ADMIN_LOGIN_NAME || 'admin';
  const password = process.env.ADMIN_PASSWORD;

  if (!password) {
    throw new Error('ADMIN_PASSWORD environment variable is required to seed admin user');
  }

  initModels(sequelize);
  await sequelize.authenticate();
  await runMigrations(sequelize);

  const existing = await User.findOne({ where: { login_name: loginName } });
  if (existing) {
    console.log(`Admin user "${loginName}" already exists (id=${existing.id}).`);
    await sequelize.close();
    return;
  }

  const passwordHash = await bcrypt.hash(password, 12);
  const user = await User.create({
    full_name: fullName,
    login_name: loginName,
    password_hash: passwordHash,
    role: 'admin',
    is_active: true,
  });

  console.log(`Created admin user "${user.login_name}" (id=${user.id}).`);
  await sequelize.close();
}

seedAdmin().catch((err) => {
  console.error(err);
  process.exit(1);
});
