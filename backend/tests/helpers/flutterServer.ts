import { createApp } from '../../src/app';
import { config } from '../../src/config/env';
import { USER_ROLES } from '../../src/models/User';
import { Contractor, ContractorProjectAccount, Project, SupervisorProject } from '../../src/models';
import { ensureTestDbReady, resetTestData, seedTestAdmin, seedCustodyWithOpening } from './testDb';

async function main() {
  if (process.env.NODE_ENV !== 'test' || config.db.name !== 'speed_exp_test' ||
      config.db.host !== '127.0.0.1' || config.db.port !== 5433) throw Error('Test DB only');
  await ensureTestDbReady();
  await resetTestData();
  const project = await Project.create({cost_center_code:'FL-01',name:'Flutter test',status:'active'});
  const contractor = await Contractor.create({name:'Test contractor',is_active:true});
  await ContractorProjectAccount.create({project_id:project.id, contractor_id:contractor.id,
    original_agreed_amount:'50000.00',agreed_on:'2026-01-01',work_description:'Test'});
  for (const role of USER_ROLES) {
    const user = await seedTestAdmin('flutter_' + role);
    await user.update({role, contractor_id: role === 'contractor' ? contractor.id : null});
    if (role === 'guard' || role === 'supervisor') {
      await SupervisorProject.create({supervisor_user_id:user.id,project_id:project.id});
    }
    if (role === 'admin') await seedCustodyWithOpening(user.id, '10000.00');
  }
  const server = createApp().listen(18437,'127.0.0.1', () => console.log('Flutter test API ready'));
  setTimeout(() => server.close(() => process.exit(0)), 300000).unref();
}
main().catch(e => {console.error(e); process.exit(1);});
