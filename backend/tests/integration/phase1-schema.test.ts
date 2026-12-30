import { beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { UniqueConstraintError } from 'sequelize';
import { sequelize } from '../../src/config/database';
import {
  Contractor,
  ContractorProjectAccount,
  ExpenseCategory,
  Project,
} from '../../src/models';
import { ensureTestDbReady, resetTestData, seedTestAdmin } from '../helpers/testDb';

describe('Phase 1: Database Schema, Migrations & Constraints', () => {
  beforeAll(async () => {
    await ensureTestDbReady();
  });

  beforeEach(async () => {
    await resetTestData();
  });

  it('registers all migrations in sequelize_meta and enforces project cost_center_code uniqueness', async () => {
    const [metaRows] = await sequelize.query('SELECT name FROM sequelize_meta ORDER BY name');
    expect((metaRows as Array<{ name: string }>).length).toBe(30);

    const p1 = await Project.create({
      cost_center_code: '111',
      name: 'مشروع الفلل السكنية',
      status: 'active',
    });
    expect(p1.cost_center_code).toBe('111');

    await expect(
      Project.create({
        cost_center_code: '111',
        name: 'مشروع مكرر',
        status: 'active',
      }),
    ).rejects.toThrow(UniqueConstraintError);
  });

  it('enforces single contractor_project_accounts per (contractor_id, project_id)', async () => {
    await seedTestAdmin();
    const project = await Project.create({
      cost_center_code: '111',
      name: 'مشروع 111',
      status: 'active',
    });
    const contractor = await Contractor.create({
      name: 'علي حميد',
      phone: '0500000001',
      reference_no: 'C-001',
    });

    const account = await ContractorProjectAccount.create({
      contractor_id: contractor.id,
      project_id: project.id,
      original_agreed_amount: '30000.00',
      agreed_on: '2026-01-05',
      work_description: 'أعمال لياسة وبلاط',
      agreement_reference: 'AGR-111-01',
    });
    expect(account.original_agreed_amount).toBe('30000.00');

    await expect(
      ContractorProjectAccount.create({
        contractor_id: contractor.id,
        project_id: project.id,
        original_agreed_amount: '15000.00',
        agreed_on: '2026-01-06',
        work_description: 'اتفاق مكرر',
      }),
    ).rejects.toThrow(UniqueConstraintError);

    // Separate agreements per expense category in the same project are allowed
    const catPlaster = await ExpenseCategory.create({ name: 'أعمال لياسة' });
    const catTile = await ExpenseCategory.create({ name: 'أعمال بلاط' });

    const accPlaster = await ContractorProjectAccount.create({
      contractor_id: contractor.id,
      project_id: project.id,
      expense_category_id: catPlaster.id,
      original_agreed_amount: '20000.00',
      agreed_on: '2026-01-07',
      work_description: 'عقد لياسة منفصل',
    });
    const accTile = await ContractorProjectAccount.create({
      contractor_id: contractor.id,
      project_id: project.id,
      expense_category_id: catTile.id,
      original_agreed_amount: '25000.00',
      agreed_on: '2026-01-08',
      work_description: 'عقد بلاط منفصل',
    });
    expect(accPlaster.expense_category_id).toBe(catPlaster.id);
    expect(accTile.expense_category_id).toBe(catTile.id);

    // Duplicate on the exact same (contractor, project, category) is still blocked
    await expect(
      ContractorProjectAccount.create({
        contractor_id: contractor.id,
        project_id: project.id,
        expense_category_id: catPlaster.id,
        original_agreed_amount: '10000.00',
        agreed_on: '2026-01-09',
        work_description: 'عقد لياسة مكرر',
      }),
    ).rejects.toThrow(UniqueConstraintError);
  });
});

