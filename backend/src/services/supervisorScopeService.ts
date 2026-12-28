import { Transaction } from 'sequelize';
import { AppError } from '../errors/AppError';
import { Project, SupervisorProject } from '../models';

export interface ScopeActor {
  id: number;
  role: string;
  companyId?: number;
}

export async function getSupervisorProjectIds(
  userId: number,
  transaction?: Transaction,
  companyId?: number,
): Promise<number[]> {
  const rows = await SupervisorProject.findAll({
    where: { supervisor_user_id: userId },
    attributes: ['project_id'],
    ...(companyId !== undefined
      ? {
          include: [
            { model: Project, as: 'project', where: { company_id: companyId }, attributes: [] },
          ],
        }
      : {}),
    transaction,
  });
  return rows.map((r) => r.project_id);
}

export async function assertSupervisorProjectAccess(
  actor: ScopeActor | undefined,
  projectId: number | null | undefined,
  transaction?: Transaction,
): Promise<void> {
  if (!actor || (actor.role !== 'supervisor' && actor.role !== 'guard') || projectId == null) {
    return;
  }
  const assignment = await SupervisorProject.findOne({
    where: {
      supervisor_user_id: actor.id,
      project_id: projectId,
    },
    attributes: ['id'],
    transaction,
  });
  if (!assignment) {
    throw AppError.forbidden(
      'هذا المشروع غير مخصص لك. يمكنك العمل فقط على المشاريع المرتبطة بحسابك.',
    );
  }
}
