import { beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { sequelize } from '../../src/config/database';
import { Company, Contractor, ContractorExtract, ContractorProjectAccount, Project, User, UserCompany } from '../../src/models';
import { createExtract, getExtractById } from '../../src/services/extractService';
import { ensureTestDbReady, resetTestData, seedTestAdmin } from '../helpers/testDb';

const details = {
  schemaVersion: 1 as const,
  items: [{ description: 'Concrete', unit: 'm3', previousQuantity: '10', currentQuantity: '12', unitPrice: '100', previousPaid: '500' }],
  bankDetails: { bankName: 'Bank', accountHolder: 'Contractor', iban: 'SA00' },
  signatories: { projectEngineer: 'A', siteEngineer: 'B', contractor: 'C', accountsManager: 'D', projectsManager: 'E', regionalManager: 'F' },
};

describe('Contractor extract print details integration', () => {
  beforeAll(() => ensureTestDbReady());
  beforeEach(() => resetTestData());

  it('persists and reads printDetails, while keeping the manually entered amount authoritative', async () => {
    const admin = await seedTestAdmin();
    const project = await Project.create({ cost_center_code: 'PRINT-1', name: 'Print project', status: 'active' });
    const contractor = await Contractor.create({ name: 'Contractor', phone: '0500000000', reference_no: 'P-1' });
    const account = await ContractorProjectAccount.create({ contractor_id: contractor.id, project_id: project.id, original_agreed_amount: '100000.00', agreed_on: '2026-01-01', work_description: 'Work' });
    const created = await createExtract(admin.id, { contractorAccountId: account.id, amount: '4321.23', extractDate: '2026-12-30', workSummary: 'Work', printDetails: details }, 'admin', project.company_id!);
    const read = await getExtractById(created.id);
    expect(read.amount).toBe('4321.23');
    expect(read.print_details).toEqual(details);
  });

  it('denies cross-company reads', async () => {
    const admin = await seedTestAdmin('admin-a');
    const companyB = await Company.findOrCreate({ where: { code: 'company-b-print-test' }, defaults: { name: 'Company B', is_active: true } }).then(([company]) => company);
    const userB = await User.create({ full_name: 'B', login_name: 'admin-b', password_hash: 'not-used', role: 'admin', is_active: true });
    await UserCompany.create({ user_id: userB.id, company_id: companyB.id, is_default: true });
    const project = await Project.create({ cost_center_code: 'PRINT-2', name: 'Private project', status: 'active', company_id: companyB.id });
    const contractor = await Contractor.create({ name: 'Contractor B', phone: '0500000001', reference_no: 'P-2' });
    const account = await ContractorProjectAccount.create({ contractor_id: contractor.id, project_id: project.id, original_agreed_amount: '1000.00', agreed_on: '2026-01-01', work_description: 'Work' });
    const extract = await ContractorExtract.create({ extract_no: 'M-B-0001', contractor_account_id: account.id, supervisor_user_id: userB.id, extract_date: '2026-12-30', amount: '10.00', work_summary: 'Work', notes: null, print_details: details });
    await expect(getExtractById(extract.id, undefined, { id: admin.id, role: 'admin', companyId: project.company_id! - 1 })).rejects.toThrow();
  });
});
