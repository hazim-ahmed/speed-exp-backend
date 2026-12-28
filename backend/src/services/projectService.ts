import { Op } from 'sequelize';
import { redisCache } from '../config/redis';
import { AppError } from '../errors/AppError';
import { ErrorCodes } from '../errors/errorCodes';
import { ExpenseCategory, Project, ProjectStatus } from '../models';
import {
  assertSupervisorProjectAccess,
  getSupervisorProjectIds,
  ScopeActor,
} from './supervisorScopeService';

export async function createProject(input: {
  costCenterCode: string;
  name: string;
  status?: ProjectStatus;
  companyId: number;
}) {
  const existing = await Project.findOne({
    where: { cost_center_code: input.costCenterCode },
  });
  if (existing) {
    throw AppError.conflict(
      ErrorCodes.DUPLICATE_RECORD,
      `رقم مركز التكلفة "${input.costCenterCode}" مستخدم لمشروع آخر بالفعل`,
    );
  }

  const project = await Project.create({
    cost_center_code: input.costCenterCode,
    name: input.name,
    status: input.status ?? 'active',
    company_id: input.companyId,
  });
  await redisCache.invalidatePrefix('projects:');
  return project;
}

export async function listProjects(
  filters: { status?: ProjectStatus; search?: string },
  actor?: ScopeActor,
) {
  const isSupervisor = actor?.role === 'supervisor';
  const companyId = actor?.companyId;
  const cacheScope = `${companyId ?? 'all'}:${filters.status ?? 'all'}:${filters.search ?? ''}`;
  const cacheKey = isSupervisor
    ? `projects:list:sup:${actor.id}:${cacheScope}`
    : `projects:list:${cacheScope}`;
  const cached = await redisCache.getJson<Project[]>(cacheKey);
  if (cached) return cached;

  const where: Record<string, unknown> = {};
  if (companyId !== undefined) {
    where.company_id = companyId;
  }
  if (isSupervisor) {
    const assignedIds = await getSupervisorProjectIds(actor.id, undefined, companyId);
    if (assignedIds.length === 0) {
      await redisCache.setJson(cacheKey, [], 120);
      return [];
    }
    where.id = { [Op.in]: assignedIds };
  }
  if (filters.status) {
    where.status = filters.status;
  }
  if (filters.search) {
    where[Op.or as unknown as string] = [
      { cost_center_code: { [Op.iLike]: `%${filters.search}%` } },
      { name: { [Op.iLike]: `%${filters.search}%` } },
    ];
  }
  const rows = await Project.findAll({
    where,
    order: [['cost_center_code', 'ASC']],
  });
  await redisCache.setJson(cacheKey, rows, 120);
  return rows;
}

export async function getProjectById(projectId: number, actor?: ScopeActor) {
  await assertSupervisorProjectAccess(actor, projectId);
  const project = await Project.findByPk(projectId);
  if (project && actor?.companyId !== undefined && project.company_id !== actor.companyId) {
    throw AppError.notFound('المشروع غير موجود في الشركة الحالية');
  }
  if (!project) {
    throw AppError.notFound('المشروع غير موجود');
  }
  return project;
}

export async function updateProject(
  projectId: number,
  input: { name?: string; status?: ProjectStatus },
) {
  const project = await getProjectById(projectId);
  if (input.name !== undefined) {
    project.name = input.name;
  }
  if (input.status !== undefined) {
    project.status = input.status;
  }
  await project.save();
  await redisCache.invalidatePrefix('projects:');
  return project;
}

export const DEFAULT_EXPENSE_CATEGORY_NAMES = [
  'مواد ومستلزمات موقع',
  'أجور عمالة يومية',
  'نقل ومعدات',
  'وقود ومحروقات',
  'مصاريف موقع نثرية',
] as const;

export const DEFAULT_FALLBACK_EXPENSE_CATEGORY_NAME = 'مصاريف موقع نثرية';

const EXPENSE_CATEGORIES_CACHE_KEY = 'expense_categories:list:global';

export async function ensureDefaultExpenseCategories(): Promise<ExpenseCategory[]> {
  const existingCount = await ExpenseCategory.count();
  if (existingCount === 0) {
    await ExpenseCategory.bulkCreate(
      DEFAULT_EXPENSE_CATEGORY_NAMES.map((name) => ({
        name,
        is_active: true,
      })),
      { ignoreDuplicates: true },
    );
    await redisCache.invalidatePrefix('expense_categories:');
  }
  return ExpenseCategory.findAll({ order: [['name', 'ASC']] });
}

export async function createExpenseCategory(name: string) {
  const existing = await ExpenseCategory.findOne({ where: { name } });
  if (existing) {
    throw AppError.conflict(ErrorCodes.DUPLICATE_RECORD, `بند المصروف "${name}" مسجل مسبقًا`);
  }
  const cat = await ExpenseCategory.create({ name, is_active: true });
  await redisCache.invalidatePrefix('expense_categories:');
  return cat;
}

export async function listExpenseCategories() {
  const cached = await redisCache.getJson<ExpenseCategory[]>(EXPENSE_CATEGORIES_CACHE_KEY);
  if (cached && cached.length > 0) return cached;
  let rows = await ExpenseCategory.findAll({ order: [['name', 'ASC']] });
  if (rows.length === 0) {
    rows = await ensureDefaultExpenseCategories();
  } else if (!rows.some((r) => r.is_active)) {
    const [fallback, created] = await ExpenseCategory.findOrCreate({
      where: { name: DEFAULT_FALLBACK_EXPENSE_CATEGORY_NAME },
      defaults: { name: DEFAULT_FALLBACK_EXPENSE_CATEGORY_NAME, is_active: true },
    });
    if (!created && !fallback.is_active) {
      fallback.is_active = true;
      await fallback.save();
    }
    rows = await ExpenseCategory.findAll({ order: [['name', 'ASC']] });
  }
  await redisCache.setJson(EXPENSE_CATEGORIES_CACHE_KEY, rows, 120);
  return rows;
}

export async function updateExpenseCategory(
  id: number,
  input: { name?: string; isActive?: boolean },
) {
  const category = await ExpenseCategory.findByPk(id);
  if (!category) {
    throw AppError.notFound('بند المصروف غير موجود');
  }
  if (input.name !== undefined) {
    category.name = input.name;
  }
  if (input.isActive !== undefined) {
    category.is_active = input.isActive;
  }
  await category.save();
  await redisCache.invalidatePrefix('expense_categories:');
  return category;
}
