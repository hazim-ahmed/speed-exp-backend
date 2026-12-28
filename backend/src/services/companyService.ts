import { Transaction } from 'sequelize';
import { sequelize } from '../config/database';
import { Company, UserCompany } from '../models';
import { AppError } from '../errors/AppError';

export interface UpdateCompanyProfileInput {
  name?: string;
  legalName?: string | null;
  crNumber?: string | null;
  vatNumber?: string | null;
  address?: string | null;
  phone?: string | null;
}

export async function listForUser(userId: number) {
  const rows = await UserCompany.findAll({
    where: { user_id: userId },
    include: [{ model: Company, as: 'company', where: { is_active: true } }],
    order: [['is_default', 'DESC'], ['company_id', 'ASC']],
  });
  return rows.map((row) => {
    const company = (row as UserCompany & { company?: Company }).company!;
    return {
      id: company.id,
      code: company.code,
      name: company.name,
      legalName: company.legal_name ?? company.name,
      crNumber: company.cr_number ?? null,
      vatNumber: company.vat_number ?? null,
      address: company.address ?? null,
      phone: company.phone ?? null,
      isDefault: row.is_default,
    };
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
      throw AppError.forbidden('لا تملك صلاحية الوصول إلى هذه الشركة أو أنها غير نشطة');
    }
    return id;
  }
  if (raw !== undefined) throw AppError.forbidden('معرف الشركة غير صالح');
  return companies.find((c) => c.isDefault)?.id ?? companies[0].id;
}

export async function getCompanyById(
  companyId: number,
  transaction?: Transaction,
): Promise<Company> {
  const company = await Company.findByPk(companyId, { transaction });
  if (!company) throw AppError.notFound('الشركة غير موجودة');
  return company;
}

export async function getCompanyDisplayName(
  companyId: number,
  transaction?: Transaction,
): Promise<string> {
  const company = await getCompanyById(companyId, transaction);
  return company.legal_name?.trim() || company.name;
}

export async function updateCompanyProfile(
  companyId: number,
  input: UpdateCompanyProfileInput,
): Promise<Company> {
  const company = await getCompanyById(companyId);
  const optionalText = (value: string | null) => value?.trim() || null;
  if (input.name !== undefined) company.name = input.name.trim();
  if (input.legalName !== undefined) company.legal_name = optionalText(input.legalName);
  if (input.crNumber !== undefined) company.cr_number = optionalText(input.crNumber);
  if (input.vatNumber !== undefined) company.vat_number = optionalText(input.vatNumber);
  if (input.address !== undefined) company.address = optionalText(input.address);
  if (input.phone !== undefined) company.phone = optionalText(input.phone);
  await company.save();
  return company;
}

export async function setDefaultCompany(userId: number, companyId: number): Promise<void> {
  await sequelize.transaction(async (transaction) => {
    const memberships = await UserCompany.findAll({
      where: { user_id: userId },
      transaction,
      lock: Transaction.LOCK.UPDATE,
    });
    if (!memberships.some((membership) => membership.company_id === companyId)) {
      throw AppError.forbidden('لا تملك صلاحية الوصول إلى هذه الشركة');
    }
    const company = await getCompanyById(companyId, transaction);
    if (!company.is_active) throw AppError.forbidden('الشركة المحددة غير نشطة');

    await UserCompany.update(
      { is_default: false },
      { where: { user_id: userId }, transaction },
    );
    await UserCompany.update(
      { is_default: true },
      { where: { user_id: userId, company_id: companyId }, transaction },
    );
  });
}
