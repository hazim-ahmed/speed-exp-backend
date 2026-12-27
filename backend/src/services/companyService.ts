import { Company, UserCompany } from '../models';
import { AppError } from '../errors/AppError';

export async function listForUser(userId: number) {
  const rows = await UserCompany.findAll({
    where: { user_id: userId },
    include: [{ model: Company, as: 'company', where: { is_active: true } }],
    order: [['is_default', 'DESC'], ['company_id', 'ASC']],
  });
  return rows.map((row) => {
    const company = (row as UserCompany & { company?: Company }).company!;
    return { id: company.id, code: company.code, name: company.name, isDefault: row.is_default };
  });
}

export async function assertMembership(userId: number, companyId: number): Promise<void> {
  const membership = await UserCompany.findOne({ where: { user_id: userId, company_id: companyId } });
  if (!membership) throw AppError.forbidden('لا تملك صلاحية الوصول إلى هذه الشركة');
}

export async function resolveForUser(userId: number, requested?: string | string[]): Promise<number> {
  const companies = await listForUser(userId);
  if (!companies.length) throw AppError.forbidden('لا توجد شركة مرتبطة بحساب المستخدم');
  const raw = Array.isArray(requested) ? requested[0] : requested;
  if (raw && /^\d+$/.test(raw)) {
    const id = Number(raw);
    if (!companies.some((company) => company.id === id)) {
      throw AppError.forbidden('لا تملك صلاحية الوصول إلى هذا الفرع أو أنه غير نشط');
    }
    return id;
  }
  if (raw !== undefined) throw AppError.forbidden('معرف الفرع غير صالح');
  return companies.find((c) => c.isDefault)?.id ?? companies[0].id;
}
