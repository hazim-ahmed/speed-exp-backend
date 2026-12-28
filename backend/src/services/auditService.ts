import { Op } from 'sequelize';
import { AuditEvent, User } from '../models';

export interface AuditEventDto {
  id: number;
  entityType: string;
  entityId: number;
  action: string;
  actorUserId: number;
  actorName: string | null;
  actorLoginName: string | null;
  actorRole: string | null;
  occurredAt: Date;
  reason: string | null;
  metadata: Record<string, unknown> | null;
}

type HydratedAudit = AuditEvent & {
  actor?: User | null;
};

function toAuditDto(row: HydratedAudit): AuditEventDto {
  return {
    id: row.id,
    entityType: row.entity_type,
    entityId: row.entity_id,
    action: row.action,
    actorUserId: row.actor_user_id,
    actorName: row.actor?.full_name ?? null,
    actorLoginName: row.actor?.login_name ?? null,
    actorRole: row.actor?.role ?? null,
    occurredAt: row.occurred_at,
    reason: row.reason ?? null,
    metadata: row.metadata ?? null,
  };
}

export async function listAuditEvents(filters: {
  entityType?: string;
  action?: string;
  actorUserId?: number;
  q?: string;
  page?: number;
  limit?: number;
  companyId?: number;
}) {
  const page = filters.page && filters.page > 0 ? filters.page : 1;
  const limit = filters.limit && filters.limit > 0 ? Math.min(filters.limit, 100) : 30;
  const offset = (page - 1) * limit;

  const andClauses: Array<Record<string | symbol, unknown>> = [];
  if (filters.companyId) {
    andClauses.push({
      [Op.or]: [{ company_id: filters.companyId }, { company_id: null }],
    });
  }
  if (filters.entityType?.trim()) {
    andClauses.push({ entity_type: filters.entityType.trim() });
  }
  if (filters.action?.trim()) {
    andClauses.push({ action: filters.action.trim() });
  }
  if (filters.actorUserId) {
    andClauses.push({ actor_user_id: filters.actorUserId });
  }
  const search = filters.q?.trim();
  if (search) {
    const pattern = `%${search}%`;
    andClauses.push({
      [Op.or]: [
        { entity_type: { [Op.iLike]: pattern } },
        { action: { [Op.iLike]: pattern } },
        { reason: { [Op.iLike]: pattern } },
      ],
    });
  }
  const where: Record<string | symbol, unknown> =
    andClauses.length > 0 ? { [Op.and]: andClauses } : {};

  const { rows, count } = await AuditEvent.findAndCountAll({
    where,
    include: [
      {
        model: User,
        as: 'actor',
        attributes: ['id', 'full_name', 'login_name', 'role'],
        required: false,
      },
    ],
    order: [
      ['occurred_at', 'DESC'],
      ['id', 'DESC'],
    ],
    limit,
    offset,
  });

  return {
    items: (rows as HydratedAudit[]).map(toAuditDto),
    meta: {
      total: count,
      page,
      limit,
      totalPages: Math.max(1, Math.ceil(count / limit)),
    },
  };
}
