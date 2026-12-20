import { QueryInterface } from 'sequelize';

export const DEFAULT_EXPENSE_CATEGORY_NAMES = [
  'مواد ومستلزمات موقع',
  'أجور عمالة يومية',
  'نقل ومعدات',
  'وقود ومحروقات',
  'مصاريف موقع نثرية',
] as const;

export async function up(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.sequelize.query(
    `
    INSERT INTO expense_categories (name, is_active, created_at, updated_at)
    VALUES
      ('مواد ومستلزمات موقع', TRUE, NOW(), NOW()),
      ('أجور عمالة يومية', TRUE, NOW(), NOW()),
      ('نقل ومعدات', TRUE, NOW(), NOW()),
      ('وقود ومحروقات', TRUE, NOW(), NOW()),
      ('مصاريف موقع نثرية', TRUE, NOW(), NOW())
    ON CONFLICT (name) DO NOTHING;
    `,
  );
}

export async function down(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.sequelize.query(
    `
    DELETE FROM expense_categories AS ec
    WHERE ec.name IN (
      'مواد ومستلزمات موقع',
      'أجور عمالة يومية',
      'نقل ومعدات',
      'وقود ومحروقات',
      'مصاريف موقع نثرية'
    )
    AND NOT EXISTS (
      SELECT 1 FROM voucher_lines vl WHERE vl.expense_category_id = ec.id
    )
    AND NOT EXISTS (
      SELECT 1 FROM project_cost_entries pce WHERE pce.expense_category_id = ec.id
    )
    AND NOT EXISTS (
      SELECT 1 FROM contractor_project_accounts cpa WHERE cpa.expense_category_id = ec.id
    );
    `,
  );
}
