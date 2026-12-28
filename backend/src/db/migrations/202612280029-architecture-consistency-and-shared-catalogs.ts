import { QueryInterface } from 'sequelize';

const HOLDING_ID = `(SELECT id FROM companies WHERE code = 'holding')`;

function ensureUniqueColumnSql(table: string, column: string, constraint: string): string {
  return `
    DO $$
    BEGIN
      IF NOT EXISTS (
        SELECT 1
        FROM pg_index i
        JOIN pg_attribute a ON a.attrelid = i.indrelid AND a.attnum = i.indkey[0]
        WHERE i.indrelid = '${table}'::regclass
          AND i.indisunique
          AND i.indpred IS NULL
          AND i.indnkeyatts = 1
          AND a.attname = '${column}'
      ) THEN
        ALTER TABLE ${table} ADD CONSTRAINT ${constraint} UNIQUE (${column});
      END IF;
    END $$;
  `;
}

export async function up(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.sequelize.transaction(async (transaction) => {
    const run = (sql: string) => queryInterface.sequelize.query(sql, { transaction });

    await run(`
      ALTER TABLE companies
        ADD COLUMN legal_name VARCHAR(250),
        ADD COLUMN cr_number VARCHAR(100),
        ADD COLUMN vat_number VARCHAR(100),
        ADD COLUMN address TEXT,
        ADD COLUMN phone VARCHAR(60);
      UPDATE companies SET legal_name = name WHERE legal_name IS NULL;
    `);

    // Shared catalogs: merge duplicate category names before dropping the company scope.
    await run(`
      CREATE TEMP TABLE tmp_expense_category_merge ON COMMIT DROP AS
        SELECT id AS old_id, keep_id
        FROM (SELECT id, MIN(id) OVER (PARTITION BY name) AS keep_id FROM expense_categories) ranked
        WHERE id <> keep_id;

      UPDATE expense_categories ec SET is_active = TRUE
        FROM tmp_expense_category_merge m
        JOIN expense_categories dup ON dup.id = m.old_id
        WHERE ec.id = m.keep_id AND dup.is_active;
      UPDATE voucher_lines t SET expense_category_id = m.keep_id
        FROM tmp_expense_category_merge m WHERE t.expense_category_id = m.old_id;
      UPDATE project_cost_entries t SET expense_category_id = m.keep_id
        FROM tmp_expense_category_merge m WHERE t.expense_category_id = m.old_id;
      UPDATE contractor_project_accounts t SET expense_category_id = m.keep_id
        FROM tmp_expense_category_merge m WHERE t.expense_category_id = m.old_id;
      UPDATE disbursement_orders t SET expense_category_id = m.keep_id
        FROM tmp_expense_category_merge m WHERE t.expense_category_id = m.old_id;
      DELETE FROM expense_categories ec
        USING tmp_expense_category_merge m WHERE ec.id = m.old_id;
    `);
    await run(ensureUniqueColumnSql('expense_categories', 'name', 'uq_expense_categories_name'));
    await run(ensureUniqueColumnSql('contractors', 'reference_no', 'uq_contractors_reference_no'));
    await run(`
      DROP INDEX IF EXISTS idx_contractors_company;
      DROP INDEX IF EXISTS idx_expense_categories_company;
      ALTER TABLE contractors DROP COLUMN company_id;
      ALTER TABLE expense_categories DROP COLUMN company_id;
    `);

    await run(`
      ALTER TABLE projects ADD CONSTRAINT uq_projects_id_company UNIQUE (id, company_id);

      ALTER TABLE contractor_project_accounts ADD COLUMN company_id INTEGER;
      UPDATE contractor_project_accounts cpa
        SET company_id = p.company_id
        FROM projects p WHERE p.id = cpa.project_id;
      ALTER TABLE contractor_project_accounts ALTER COLUMN company_id SET NOT NULL;
      CREATE INDEX idx_contractor_project_accounts_company
        ON contractor_project_accounts (company_id);
      ALTER TABLE contractor_project_accounts
        ADD CONSTRAINT fk_cpa_project_company
        FOREIGN KEY (project_id, company_id) REFERENCES projects (id, company_id)
        ON UPDATE CASCADE ON DELETE RESTRICT;
    `);

    await run(`
      ALTER TABLE project_cost_entries
        ADD COLUMN extract_id INTEGER NULL
        REFERENCES contractor_extracts (id) ON UPDATE CASCADE ON DELETE SET NULL;
      CREATE UNIQUE INDEX uq_project_cost_entries_extract_id
        ON project_cost_entries (extract_id) WHERE extract_id IS NOT NULL;
    `);

    await run(`
      ALTER TABLE voucher_sequences ADD COLUMN company_id INTEGER;
      UPDATE voucher_sequences SET company_id = ${HOLDING_ID};
      ALTER TABLE voucher_sequences
        ALTER COLUMN company_id SET DEFAULT 1,
        ALTER COLUMN company_id SET NOT NULL,
        ADD CONSTRAINT fk_voucher_sequences_company
          FOREIGN KEY (company_id) REFERENCES companies (id)
          ON UPDATE CASCADE ON DELETE CASCADE,
        DROP CONSTRAINT IF EXISTS voucher_sequences_pkey;
      ALTER TABLE voucher_sequences
        ADD CONSTRAINT voucher_sequences_pkey PRIMARY KEY (company_id, prefix, year);
    `);

    await run(`
      ALTER TABLE idempotency_keys ADD COLUMN company_id INTEGER;
      UPDATE idempotency_keys SET company_id = ${HOLDING_ID};
      ALTER TABLE idempotency_keys
        ALTER COLUMN company_id SET NOT NULL,
        ADD CONSTRAINT fk_idempotency_keys_company
          FOREIGN KEY (company_id) REFERENCES companies (id)
          ON UPDATE CASCADE ON DELETE CASCADE;
      DROP INDEX IF EXISTS uq_idempotency_keys_user_scope_key;
      CREATE UNIQUE INDEX uq_idempotency_keys_company_user_scope_key
        ON idempotency_keys (company_id, user_id, scope, idempotency_key);
    `);

    await run(`
      ALTER TABLE notifications ADD COLUMN company_id INTEGER NULL
        REFERENCES companies (id) ON UPDATE CASCADE ON DELETE SET NULL;
      CREATE INDEX idx_notifications_company ON notifications (company_id);
      ALTER TABLE audit_events ADD COLUMN company_id INTEGER NULL
        REFERENCES companies (id) ON UPDATE CASCADE ON DELETE SET NULL;
      CREATE INDEX idx_audit_events_company ON audit_events (company_id);
    `);

    // Undo the 028 CROSS JOIN for operational roles. A zero opening movement is created
    // automatically with every custody, so it does not count as evidence of real activity.
    await run(`
      CREATE TEMP TABLE tmp_membership_keep ON COMMIT DROP AS
        SELECT uc.user_id, uc.company_id
        FROM user_companies uc
        JOIN users u ON u.id = uc.user_id
        WHERE u.role IN ('admin', 'board_member')
          OR EXISTS (
            SELECT 1 FROM supervisor_projects sp
            JOIN projects p ON p.id = sp.project_id
            WHERE sp.supervisor_user_id = uc.user_id AND p.company_id = uc.company_id
          )
          OR EXISTS (
            SELECT 1 FROM contractor_project_accounts cpa
            WHERE cpa.contractor_id = u.contractor_id AND cpa.company_id = uc.company_id
          )
          OR EXISTS (
            SELECT 1 FROM cash_custody cc
            JOIN cash_movements cm ON cm.custody_id = cc.id
            WHERE cc.holder_user_id = uc.user_id
              AND cc.company_id = uc.company_id
              AND (cm.movement_type <> 'opening' OR cm.amount > 0)
          );

      INSERT INTO tmp_membership_keep (user_id, company_id)
        SELECT DISTINCT ON (uc.user_id) uc.user_id, uc.company_id
        FROM user_companies uc
        JOIN companies c ON c.id = uc.company_id
        WHERE NOT EXISTS (SELECT 1 FROM tmp_membership_keep k WHERE k.user_id = uc.user_id)
        ORDER BY uc.user_id, uc.is_default DESC, (c.code = 'holding') DESC, uc.company_id;

      DELETE FROM user_companies uc
        WHERE NOT EXISTS (
          SELECT 1 FROM tmp_membership_keep k
          WHERE k.user_id = uc.user_id AND k.company_id = uc.company_id
        );

      INSERT INTO user_companies (user_id, company_id, is_default)
        SELECT u.id, c.id, TRUE
        FROM users u JOIN companies c ON c.code = 'holding'
        WHERE NOT EXISTS (SELECT 1 FROM user_companies uc WHERE uc.user_id = u.id);

      UPDATE user_companies uc
        SET is_default = (ranked.rn = 1)
        FROM (
          SELECT m.user_id, m.company_id,
            ROW_NUMBER() OVER (
              PARTITION BY m.user_id
              ORDER BY m.is_default DESC, (c.code = 'holding') DESC, m.company_id
            ) AS rn
          FROM user_companies m JOIN companies c ON c.id = m.company_id
        ) ranked
        WHERE ranked.user_id = uc.user_id
          AND ranked.company_id = uc.company_id
          AND uc.is_default IS DISTINCT FROM (ranked.rn = 1);
    `);

    await run(`
      UPDATE disbursement_orders o
        SET company_id = p.company_id
        FROM projects p
        WHERE p.id = o.project_id
          AND o.company_id <> p.company_id
          AND o.paid_voucher_id IS NULL
          AND NOT EXISTS (
            SELECT 1 FROM disbursement_order_payments pay WHERE pay.disbursement_order_id = o.id
          );
    `);

    // Independent counters reissue the same number in each company, so document numbers can no
    // longer be globally unique. Extracts have no company column; their account scopes them.
    await run(`
      ALTER TABLE vouchers DROP CONSTRAINT IF EXISTS vouchers_voucher_no_key;
      ALTER TABLE vouchers
        ADD CONSTRAINT uq_vouchers_company_voucher_no UNIQUE (company_id, voucher_no);
      ALTER TABLE disbursement_orders DROP CONSTRAINT IF EXISTS disbursement_orders_order_no_key;
      ALTER TABLE disbursement_orders
        ADD CONSTRAINT uq_disbursement_orders_company_order_no UNIQUE (company_id, order_no);
      ALTER TABLE contractor_extracts DROP CONSTRAINT IF EXISTS contractor_extracts_extract_no_key;
      ALTER TABLE contractor_extracts
        ADD CONSTRAINT uq_contractor_extracts_account_extract_no
        UNIQUE (contractor_account_id, extract_no);
    `);

    // Numbers already issued to a company from the shared counter must not be issued again.
    await run(`
      INSERT INTO voucher_sequences (company_id, prefix, year, last_seq)
        SELECT company_id, prefix, 0, MAX(seq)
        FROM (
          SELECT company_id,
            'SUP-' || split_part(voucher_no, '-', 1) AS prefix,
            split_part(voucher_no, '-', 2)::INTEGER AS seq
          FROM vouchers WHERE voucher_no ~ '^[0-9]{2}-[0-9]{1,9}$'
          UNION ALL
          SELECT cpa.company_id,
            'EXT-' || split_part(e.extract_no, '-', 2),
            split_part(e.extract_no, '-', 3)::INTEGER
          FROM contractor_extracts e
          JOIN contractor_project_accounts cpa ON cpa.id = e.contractor_account_id
          WHERE e.extract_no ~ '^M-[0-9]{2}-[0-9]{1,9}$'
          UNION ALL
          SELECT company_id, 'DSB', split_part(order_no, '-', 2)::INTEGER
          FROM disbursement_orders WHERE order_no ~ '^DSB-[0-9]{1,9}$'
        ) issued
        GROUP BY company_id, prefix
      ON CONFLICT (company_id, prefix, year)
        DO UPDATE SET last_seq = GREATEST(voucher_sequences.last_seq, EXCLUDED.last_seq);
    `);

    // foreign_key_violation is used so the API error handler maps these to a 400 response.
    await run(`
      CREATE FUNCTION fn_cpa_set_company_id() RETURNS TRIGGER AS $$
      DECLARE
        v_company_id INTEGER;
      BEGIN
        SELECT company_id INTO v_company_id FROM projects WHERE id = NEW.project_id;
        IF v_company_id IS NULL THEN
          RAISE EXCEPTION 'المشروع رقم % غير موجود', NEW.project_id
            USING ERRCODE = 'foreign_key_violation';
        END IF;
        IF NEW.company_id IS NULL THEN
          NEW.company_id := v_company_id;
        ELSIF NEW.company_id <> v_company_id THEN
          RAISE EXCEPTION 'شركة حساب المقاول (%) لا تطابق شركة المشروع (%)', NEW.company_id, v_company_id
            USING ERRCODE = 'foreign_key_violation';
        END IF;
        RETURN NEW;
      END;
      $$ LANGUAGE plpgsql;
      CREATE TRIGGER trg_cpa_set_company_id
        BEFORE INSERT OR UPDATE ON contractor_project_accounts
        FOR EACH ROW EXECUTE PROCEDURE fn_cpa_set_company_id();
    `);

    // Column lists keep unrelated updates (status, notes) working on legacy mismatched rows.
    await run(`
      CREATE FUNCTION fn_voucher_lines_company_check() RETURNS TRIGGER AS $$
      DECLARE
        v_voucher_company INTEGER;
        v_ref_company INTEGER;
      BEGIN
        SELECT company_id INTO v_voucher_company FROM vouchers WHERE id = NEW.voucher_id;
        IF v_voucher_company IS NULL THEN
          RAISE EXCEPTION 'السند المرجعي (%) غير موجود', NEW.voucher_id
            USING ERRCODE = 'foreign_key_violation';
        END IF;
        IF NEW.project_id IS NOT NULL THEN
          SELECT company_id INTO v_ref_company FROM projects WHERE id = NEW.project_id;
          IF v_ref_company IS NULL OR v_ref_company IS DISTINCT FROM v_voucher_company THEN
            RAISE EXCEPTION 'شركة المشروع (%) لا تطابق شركة السند (%)', v_ref_company, v_voucher_company
              USING ERRCODE = 'foreign_key_violation';
          END IF;
        END IF;
        IF NEW.contractor_account_id IS NOT NULL THEN
          SELECT company_id INTO v_ref_company
            FROM contractor_project_accounts WHERE id = NEW.contractor_account_id;
          IF v_ref_company IS NULL OR v_ref_company IS DISTINCT FROM v_voucher_company THEN
            RAISE EXCEPTION 'شركة حساب المقاول (%) لا تطابق شركة السند (%)', v_ref_company, v_voucher_company
              USING ERRCODE = 'foreign_key_violation';
          END IF;
        END IF;
        RETURN NEW;
      END;
      $$ LANGUAGE plpgsql;
      CREATE TRIGGER trg_voucher_lines_company_check
        BEFORE INSERT OR UPDATE OF voucher_id, project_id, contractor_account_id ON voucher_lines
        FOR EACH ROW EXECUTE PROCEDURE fn_voucher_lines_company_check();

      CREATE FUNCTION fn_vouchers_company_check() RETURNS TRIGGER AS $$
      DECLARE
        v_bank_company INTEGER;
      BEGIN
        IF NEW.bank_account_id IS NOT NULL THEN
          SELECT company_id INTO v_bank_company FROM bank_accounts WHERE id = NEW.bank_account_id;
          IF v_bank_company IS NULL OR v_bank_company IS DISTINCT FROM NEW.company_id THEN
            RAISE EXCEPTION 'شركة الحساب البنكي (%) لا تطابق شركة السند (%)', v_bank_company, NEW.company_id
              USING ERRCODE = 'foreign_key_violation';
          END IF;
        END IF;
        RETURN NEW;
      END;
      $$ LANGUAGE plpgsql;
      CREATE TRIGGER trg_vouchers_company_check
        BEFORE INSERT OR UPDATE OF company_id, bank_account_id ON vouchers
        FOR EACH ROW EXECUTE PROCEDURE fn_vouchers_company_check();

      CREATE FUNCTION fn_cheques_company_check() RETURNS TRIGGER AS $$
      DECLARE
        v_bank_company INTEGER;
        v_voucher_company INTEGER;
      BEGIN
        SELECT company_id INTO v_bank_company FROM bank_accounts WHERE id = NEW.bank_account_id;
        SELECT company_id INTO v_voucher_company FROM vouchers WHERE id = NEW.voucher_id;
        IF v_bank_company IS NULL OR v_voucher_company IS NULL OR v_bank_company IS DISTINCT FROM v_voucher_company THEN
          RAISE EXCEPTION 'شركة الحساب البنكي للشيك (%) لا تطابق شركة السند (%)', v_bank_company, v_voucher_company
            USING ERRCODE = 'foreign_key_violation';
        END IF;
        RETURN NEW;
      END;
      $$ LANGUAGE plpgsql;
      CREATE TRIGGER trg_cheques_company_check
        BEFORE INSERT OR UPDATE OF bank_account_id, voucher_id ON cheques
        FOR EACH ROW EXECUTE PROCEDURE fn_cheques_company_check();

      CREATE FUNCTION fn_cash_movements_company_check() RETURNS TRIGGER AS $$
      DECLARE
        v_custody_company INTEGER;
        v_voucher_company INTEGER;
      BEGIN
        IF NEW.voucher_id IS NOT NULL THEN
          SELECT company_id INTO v_custody_company FROM cash_custody WHERE id = NEW.custody_id;
          SELECT company_id INTO v_voucher_company FROM vouchers WHERE id = NEW.voucher_id;
          IF v_custody_company IS NULL OR v_voucher_company IS NULL OR v_custody_company IS DISTINCT FROM v_voucher_company THEN
            RAISE EXCEPTION 'شركة العهدة (%) لا تطابق شركة السند (%)', v_custody_company, v_voucher_company
              USING ERRCODE = 'foreign_key_violation';
          END IF;
        END IF;
        RETURN NEW;
      END;
      $$ LANGUAGE plpgsql;
      CREATE TRIGGER trg_cash_movements_company_check
        BEFORE INSERT OR UPDATE OF custody_id, voucher_id ON cash_movements
        FOR EACH ROW EXECUTE PROCEDURE fn_cash_movements_company_check();

      CREATE FUNCTION fn_disbursement_orders_company_check() RETURNS TRIGGER AS $$
      DECLARE
        v_project_company INTEGER;
      BEGIN
        IF NEW.project_id IS NOT NULL THEN
          SELECT company_id INTO v_project_company FROM projects WHERE id = NEW.project_id;
          IF v_project_company IS NULL OR v_project_company IS DISTINCT FROM NEW.company_id THEN
            RAISE EXCEPTION 'شركة المشروع (%) لا تطابق شركة أمر الصرف (%)', v_project_company, NEW.company_id
              USING ERRCODE = 'foreign_key_violation';
          END IF;
        END IF;
        RETURN NEW;
      END;
      $$ LANGUAGE plpgsql;
      CREATE TRIGGER trg_disbursement_orders_company_check
        BEFORE INSERT OR UPDATE OF company_id, project_id ON disbursement_orders
        FOR EACH ROW EXECUTE PROCEDURE fn_disbursement_orders_company_check();
    `);
  });
}

/**
 * Restores the previous schema. Data corrections (removed memberships, merged categories,
 * realigned disbursement orders) are intentionally not reverted.
 *
 * Fails and rolls back if two companies have since issued the same document number: the old
 * schema requires global uniqueness and issued numbers must not be rewritten silently.
 */
export async function down(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.sequelize.transaction(async (transaction) => {
    const run = (sql: string) => queryInterface.sequelize.query(sql, { transaction });

    await run(`
      DROP TRIGGER IF EXISTS trg_disbursement_orders_company_check ON disbursement_orders;
      DROP TRIGGER IF EXISTS trg_cash_movements_company_check ON cash_movements;
      DROP TRIGGER IF EXISTS trg_cheques_company_check ON cheques;
      DROP TRIGGER IF EXISTS trg_vouchers_company_check ON vouchers;
      DROP TRIGGER IF EXISTS trg_voucher_lines_company_check ON voucher_lines;
      DROP TRIGGER IF EXISTS trg_cpa_set_company_id ON contractor_project_accounts;
      DROP FUNCTION IF EXISTS fn_disbursement_orders_company_check();
      DROP FUNCTION IF EXISTS fn_cash_movements_company_check();
      DROP FUNCTION IF EXISTS fn_cheques_company_check();
      DROP FUNCTION IF EXISTS fn_vouchers_company_check();
      DROP FUNCTION IF EXISTS fn_voucher_lines_company_check();
      DROP FUNCTION IF EXISTS fn_cpa_set_company_id();
    `);

    await run(`
      DROP INDEX IF EXISTS idx_audit_events_company;
      ALTER TABLE audit_events DROP COLUMN company_id;
      DROP INDEX IF EXISTS idx_notifications_company;
      ALTER TABLE notifications DROP COLUMN company_id;
    `);

    await run(`
      DROP INDEX IF EXISTS uq_idempotency_keys_company_user_scope_key;
      DELETE FROM idempotency_keys newer
        USING idempotency_keys older
        WHERE newer.user_id = older.user_id
          AND newer.scope = older.scope
          AND newer.idempotency_key = older.idempotency_key
          AND newer.id > older.id;
      ALTER TABLE idempotency_keys DROP COLUMN company_id;
      CREATE UNIQUE INDEX uq_idempotency_keys_user_scope_key
        ON idempotency_keys (user_id, scope, idempotency_key);
    `);

    await run(`
      ALTER TABLE contractor_extracts
        DROP CONSTRAINT IF EXISTS uq_contractor_extracts_account_extract_no;
      ALTER TABLE contractor_extracts
        ADD CONSTRAINT contractor_extracts_extract_no_key UNIQUE (extract_no);
      ALTER TABLE disbursement_orders
        DROP CONSTRAINT IF EXISTS uq_disbursement_orders_company_order_no;
      ALTER TABLE disbursement_orders
        ADD CONSTRAINT disbursement_orders_order_no_key UNIQUE (order_no);
      ALTER TABLE vouchers DROP CONSTRAINT IF EXISTS uq_vouchers_company_voucher_no;
      ALTER TABLE vouchers ADD CONSTRAINT vouchers_voucher_no_key UNIQUE (voucher_no);
    `);

    // Collapse per-company counters to the highest value so numbers are never reissued.
    await run(`
      UPDATE voucher_sequences vs
        SET last_seq = m.max_seq
        FROM (
          SELECT prefix, year, MAX(last_seq) AS max_seq FROM voucher_sequences GROUP BY prefix, year
        ) m
        WHERE m.prefix = vs.prefix AND m.year = vs.year;
      DELETE FROM voucher_sequences a
        USING voucher_sequences b
        WHERE a.prefix = b.prefix AND a.year = b.year AND a.company_id > b.company_id;
      ALTER TABLE voucher_sequences DROP CONSTRAINT IF EXISTS voucher_sequences_pkey;
      ALTER TABLE voucher_sequences DROP COLUMN company_id;
      ALTER TABLE voucher_sequences
        ADD CONSTRAINT voucher_sequences_pkey PRIMARY KEY (prefix, year);
    `);

    await run(`
      DROP INDEX IF EXISTS uq_project_cost_entries_extract_id;
      ALTER TABLE project_cost_entries DROP COLUMN extract_id;
    `);

    await run(`
      ALTER TABLE contractor_project_accounts DROP CONSTRAINT IF EXISTS fk_cpa_project_company;
      DROP INDEX IF EXISTS idx_contractor_project_accounts_company;
      ALTER TABLE contractor_project_accounts DROP COLUMN company_id;
      ALTER TABLE projects DROP CONSTRAINT IF EXISTS uq_projects_id_company;
    `);

    for (const table of ['contractors', 'expense_categories']) {
      await run(`
        ALTER TABLE ${table} ADD COLUMN company_id INTEGER
          REFERENCES companies (id) ON UPDATE CASCADE ON DELETE RESTRICT;
        UPDATE ${table} SET company_id = ${HOLDING_ID};
        ALTER TABLE ${table} ALTER COLUMN company_id SET NOT NULL;
        CREATE INDEX idx_${table}_company ON ${table} (company_id);
      `);
    }

    await run(`
      ALTER TABLE companies
        DROP COLUMN phone,
        DROP COLUMN address,
        DROP COLUMN vat_number,
        DROP COLUMN cr_number,
        DROP COLUMN legal_name;
    `);
  });
}
