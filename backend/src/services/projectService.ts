import { Op } from 'sequelize';
import { redisCache } from '../config/redis';
import { AppError } from '../errors/AppError';
import { ErrorCodes } from '../errors/errorCodes';
import { ExpenseCategory, Project, ProjectStatus } from '../models';

export async function createProject(input: {
  costCenterCode: string;
  name: string;
  status?: ProjectStatus;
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
  });
  await redisCache.invalidatePrefix('projects:');
  return project;
}

export async function listProjects(filters: { status?: ProjectStatus; search?: string }) {
  const cacheKey = `projects:list:${filters.status ?? 'all'}:${filters.search ?? ''}`;
  const cached = await redisCache.getJson<Project[]>(cacheKey);
  if (cached) return cached;

  const where: Record<string, unknown> = {};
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

export async function getProjectById(projectId: number) {
  const project = await Project.findByPk(projectId);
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
  const cacheKey = 'expense_categories:list';
  const cached = await redisCache.getJson<ExpenseCategory[]>(cacheKey);
  if (cached) return cached;
  const rows = await ExpenseCategory.findAll({ order: [['name', 'ASC']] });
  await redisCache.setJson(cacheKey, rows, 120);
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
  return category;
}
