import { Op } from 'sequelize';
import {
  Cheque,
  ContractorExtract,
  ContractorOrder,
  ContractorProjectAccount,
  Notification,
  Project,
  SupervisorProject,
  Voucher,
} from '../models';
import { notifyRoles, notifyUsers } from './notificationService';

export interface AlertsRunResult {
  chequesAlerted: number;
  ordersAlerted: number;
  extractsAlerted: number;
}

async function hasRecentNotification(
  entityType: string,
  entityId: number,
  type: string,
): Promise<boolean> {
  const since = new Date(Date.now() - 24 * 60 * 60 * 1000);
  const count = await Notification.count({
    where: {
      entity_type: entityType,
      entity_id: entityId,
      type,
      created_at: { [Op.gte]: since },
    },
  });
  return count > 0;
}

async function getProjectCompanyId(projectId: number): Promise<number | null> {
  const project = await Project.findByPk(projectId, { attributes: ['id', 'company_id'] });
  return project?.company_id ?? null;
}

export async function runDueAlertsCheck(): Promise<AlertsRunResult> {
  const now = new Date();
  const in48Hours = new Date(now.getTime() + 48 * 60 * 60 * 1000);
  const in48DateStr = in48Hours.toISOString().slice(0, 10);
  const todayStr = now.toISOString().slice(0, 10);
  const staleCutoff = new Date(now.getTime() - 24 * 60 * 60 * 1000);

  let chequesAlerted = 0;
  let ordersAlerted = 0;
  let extractsAlerted = 0;

  // 1. Cheques due within 48 hours (or overdue)
  const dueCheques = await Cheque.findAll({
    where: {
      current_status: { [Op.in]: ['issued', 'delivered'] },
      due_on: { [Op.lte]: in48DateStr },
    },
  });

  for (const cheque of dueCheques) {
    const alreadySent = await hasRecentNotification('cheque', cheque.id, 'cheque_due_soon');
    if (alreadySent) continue;

    const voucher = await Voucher.findByPk(cheque.voucher_id, {
      attributes: ['id', 'company_id'],
    });
    const isOverdue = cheque.due_on < todayStr;
    await notifyRoles(['admin', 'treasury'], {
      type: 'cheque_due_soon',
      title: isOverdue
        ? `تنبيه: شيك مستحق ومتأخر #${cheque.cheque_no}`
        : `تنبيه: اقتراب موعد استحقاق شيك #${cheque.cheque_no}`,
      body: isOverdue
        ? `الشيك رقم ${cheque.cheque_no} استحق بتاريخ ${cheque.due_on} ولم يُحصّل بعد.`
        : `الشيك رقم ${cheque.cheque_no} يستحق بتاريخ ${cheque.due_on} (خلال 48 ساعة).`,
      entityType: 'cheque',
      entityId: cheque.id,
      companyId: voucher?.company_id ?? null,
    });
    chequesAlerted++;
  }

  // 2. Pending contractor orders older than 24h
  const staleOrders = await ContractorOrder.findAll({
    where: {
      status: 'pending',
      created_at: { [Op.lte]: staleCutoff },
    },
  });

  for (const order of staleOrders) {
    const alreadySent = await hasRecentNotification('order', order.id, 'order_pending_overdue');
    if (alreadySent) continue;

    const projectSupervisors = await SupervisorProject.findAll({
      attributes: ['supervisor_user_id'],
      where: { project_id: order.project_id },
    });
    const supervisorIds = projectSupervisors.map((s) => s.supervisor_user_id);

    const payload = {
      type: 'order_pending_overdue',
      title: `تنبيه تأخر طلبية: ${order.order_no}`,
      body: `الطلبية رقم ${order.order_no} قيد المراجعة منذ أكثر من 24 ساعة وتحتاج للبت فيها.`,
      entityType: 'order',
      entityId: order.id,
      companyId: await getProjectCompanyId(order.project_id),
    };

    await notifyRoles(['admin', 'treasury'], payload);
    if (supervisorIds.length > 0) {
      await notifyUsers(supervisorIds, payload);
    }
    ordersAlerted++;
  }

  // 3. Open contractor extracts older than 24h
  const staleExtracts = await ContractorExtract.findAll({
    where: {
      status: 'issued',
      created_at: { [Op.lte]: staleCutoff },
    },
  });

  for (const extract of staleExtracts) {
    const alreadySent = await hasRecentNotification(
      'extract',
      extract.id,
      'extract_pending_overdue',
    );
    if (alreadySent) continue;

    const account = await ContractorProjectAccount.findByPk(extract.contractor_account_id, {
      attributes: ['id', 'project_id'],
    });

    await notifyRoles(['admin', 'treasury'], {
      type: 'extract_pending_overdue',
      title: `تنبيه مستخلص مفتوح: ${extract.extract_no}`,
      body: `المستخلص رقم ${extract.extract_no} مفتوح منذ أكثر من 24 ساعة وبانتظار الصرف أو الاعتماد.`,
      entityType: 'extract',
      entityId: extract.id,
      companyId: account ? await getProjectCompanyId(account.project_id) : null,
    });
    extractsAlerted++;
  }

  return {
    chequesAlerted,
    ordersAlerted,
    extractsAlerted,
  };
}
