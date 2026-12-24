import fs from 'fs/promises';
import path from 'path';
import { QueryInterface } from 'sequelize';
import { describe, expect, it, vi } from 'vitest';

function createMockQueryInterface(): QueryInterface {
  const mockTx = {};
  const mock = {
    context: undefined,
    createTable: vi.fn().mockResolvedValue(undefined),
    dropTable: vi.fn().mockResolvedValue(undefined),
    addColumn: vi.fn().mockResolvedValue(undefined),
    removeColumn: vi.fn().mockResolvedValue(undefined),
    changeColumn: vi.fn().mockResolvedValue(undefined),
    addIndex: vi.fn().mockResolvedValue(undefined),
    removeIndex: vi.fn().mockResolvedValue(undefined),
    addConstraint: vi.fn().mockResolvedValue(undefined),
    removeConstraint: vi.fn().mockResolvedValue(undefined),
    bulkInsert: vi.fn().mockResolvedValue(undefined),
    bulkDelete: vi.fn().mockResolvedValue(undefined),
    sequelize: {
      query: vi.fn().mockResolvedValue([[], undefined]),
      transaction: vi.fn(async (cb?: (t: unknown) => unknown) => {
        if (typeof cb === 'function') {
          return cb(mockTx);
        }
        return mockTx;
      }),
    },
  };
  return mock as unknown as QueryInterface;
}

describe('Database Migrations Signature Safety Net', () => {
  const migrationsDir = path.resolve(__dirname, '../../src/db/migrations');

  it('all migration files export up(queryInterface) and down(queryInterface) without destructuring { context }', async () => {
    const entries = await fs.readdir(migrationsDir);
    const migrationFiles = entries.filter((f) => f.endsWith('.ts')).sort();

    expect(migrationFiles.length).toBe(19);

    for (const file of migrationFiles) {
      const fullPath = path.join(migrationsDir, file);
      const mod = await import(fullPath);

      expect(typeof mod.up, `${file} must export function up`).toBe('function');
      expect(typeof mod.down, `${file} must export function down`).toBe('function');

      const mockQi = createMockQueryInterface();
      expect((mockQi as unknown as { context?: unknown }).context).toBeUndefined();

      await expect(mod.up(mockQi)).resolves.toBeUndefined();
      await expect(mod.down(mockQi)).resolves.toBeUndefined();
    }
  });

  it('rejects a broken Umzug v3-style ({ context }) migration signature when called like migrator.ts', async () => {
    const brokenMigrationUp = async ({ context }: { context: QueryInterface }) => {
      await context.createTable('broken_table', {});
    };

    const mockQi = createMockQueryInterface();
    await expect(
      brokenMigrationUp(mockQi as unknown as { context: QueryInterface }),
    ).rejects.toThrow();
  });
});
