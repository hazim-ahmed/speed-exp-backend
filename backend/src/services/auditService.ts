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
}) {
  const page = filters.page && filters.page > 0 ? filters.page : 1;
  const limit = filters.limit && filters.limit > 0 ? Math.min(filters.limit, 100) : 30;
  const offset = (page - 1) * limit;

  const where: Record<string | symbol, unknown> = {};
  if (filters.entityType?.trim()) {
    where.entity_type = filters.entityType.trim();
  }
  if (filters.action?.trim()) {
    where.action = filters.action.trim();
  }
  if (filters.actorUserId) {
    where.actor_user_id = filters.actorUserId;
  }
  const search = filters.q?.trim();
  if (search) {
    const pattern = `%${search}%`;
    where[Op.or] = [
      { entity_type: { [Op.iLike]: pattern } },
      { action: { [Op.iLike]: pattern } },
      { reason: { [Op.iLike]: pattern } },
    ];
  }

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
