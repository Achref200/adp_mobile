import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { db } from '../config/database.js';
import { env, features } from '../config/env.js';
import { requireAdmin } from '../middleware/auth.js';
import { sendMail } from '../services/mailer.js';
import { notify, push, type Notice } from '../services/notifier.js';
import { reconcilePending } from '../services/payments.js';
import { planName } from '../services/plans.js';
import { noticeForReferrer } from '../services/referral.js';
import { AppError } from '../types/api.js';

const idParam = z.object({ id: z.string().uuid() });

/** A leading = + - @ would run as a formula in Excel. */
function csv(rows: Record<string, unknown>[]): string {
  const cell = (value: unknown) => {
    const text = value == null ? '' : value instanceof Date ? value.toISOString().slice(0, 10) : String(value);
    return `"${(/^[=+\-@\t\r]/.test(text) ? `'${text}` : text).replace(/"/g, '""')}"`;
  };
  if (!rows.length) return '\uFEFF';
  const keys = Object.keys(rows[0]);
  return `\uFEFF${[keys.map(cell).join(';'), ...rows.map((row) => keys.map((key) => cell(row[key])).join(';'))].join('\r\n')}`;
}

export async function adminRoutes(app: FastifyInstance): Promise<void> {
  app.addHook('preHandler', requireAdmin);

  app.get('/overview', async () => {
    const { rows } = await db.query(`SELECT
      (SELECT COUNT(*)::int FROM memberships WHERE status IN ('paymentConfirmed','pendingReview')) AS "membershipsToReview",
      (SELECT COUNT(*)::int FROM memberships WHERE status = 'submitted') AS "membershipsUnpaid",
      (SELECT COUNT(*)::int FROM memberships WHERE status = 'active' AND expires_at >= CURRENT_DATE) AS "activeMembers",
      (SELECT COUNT(*)::int FROM users WHERE deleted_at IS NULL) AS accounts,
      (SELECT COUNT(*)::int FROM (SELECT status FROM news UNION ALL SELECT status FROM projects UNION ALL SELECT status FROM events) c WHERE status = 'pending') AS "contentToReview",
      (SELECT COUNT(*)::int FROM messages WHERE handled_at IS NULL) AS messages,
      (SELECT COUNT(*)::int FROM profile_reports WHERE resolved_at IS NULL) AS reports,
      (SELECT COALESCE(SUM(amount_cents), 0)::int FROM donations WHERE status = 'confirmed' AND created_at >= DATE_TRUNC('year', NOW())) AS "donationsCents",
      (SELECT COUNT(*)::int FROM helloasso_webhook_events WHERE processed_at IS NULL) AS "paymentAlerts"`);
    return { ...rows[0], features: { ...features, helloAssoEnvironment: env.HELLOASSO_ENVIRONMENT } };
  });

  app.get('/memberships', async (request) => {
    const { filter } = z.object({ filter: z.enum(['review', 'unpaid', 'active', 'rejected']).default('review') }).parse(request.query);
    const statuses = { review: ['paymentConfirmed', 'pendingReview'], unpaid: ['submitted'], active: ['active'], rejected: ['rejected'] }[filter];
    const { rows } = await db.query(
      `SELECT m.id, m.plan, m.amount_cents AS "amountCents", m.status::text AS status, m.djerba_connection AS "djerbaConnection", m.motivation, m.submitted_at AS "submittedAt", m.paid_at AS "paidAt",
        m.expires_at::text AS "expiresAt", m.rejection_reason AS "rejectionReason", TRIM(u.first_name || ' ' || u.last_name) AS name, u.email, u.country, TRIM(r.first_name || ' ' || r.last_name) AS "referrerName"
       FROM memberships m JOIN users u ON u.id = m.user_id LEFT JOIN users r ON r.id = u.referred_by
       WHERE m.status::text = ANY($1) AND u.deleted_at IS NULL ORDER BY m.submitted_at ASC NULLS LAST LIMIT 300`, [statuses]);
    return rows;
  });

  /** `paidOffline` records a cheque, cash or transfer received by the treasurer. */
  app.post('/memberships/:id/approve', async (request) => {
    const { id } = idParam.parse(request.params);
    const { paidOffline } = z.object({ paidOffline: z.boolean().default(false) }).parse(request.body ?? {});
    const done = await db.transaction(async (tx) => {
      const { rows } = await tx.query<{ userId: string; email: string; firstName: string; plan: string; expiresAt: string }>(
        `UPDATE memberships m SET status = 'active', paid_at = COALESCE(m.paid_at, NOW()), paid_offline = $3 AND m.paid_at IS NULL, reviewed_by = $2, reviewed_at = NOW(), rejection_reason = NULL,
           expires_at = (GREATEST(CURRENT_DATE, COALESCE((SELECT MAX(o.expires_at) FROM memberships o WHERE o.user_id = m.user_id AND o.status = 'active'), CURRENT_DATE)) + make_interval(months => $4))::date
         FROM users u WHERE m.id = $1 AND u.id = m.user_id AND u.deleted_at IS NULL AND (m.status IN ('paymentConfirmed','pendingReview') OR ($3 AND m.status = 'submitted'))
         RETURNING m.user_id AS "userId", u.email, u.first_name AS "firstName", m.plan, m.expires_at::text AS "expiresAt"`, [id, request.userId, paidOffline, env.MEMBERSHIP_MONTHS]);
      const row = rows[0];
      if (!row) throw new AppError(409, 'membership_not_ready', "La cotisation n'est pas encore confirmée, ou la demande a déjà été traitée.");
      await tx.query("UPDATE memberships SET status = 'expired' WHERE user_id = $1 AND status = 'active' AND id <> $2", [row.userId, id]);
      const notice: Notice = { kind: 'membership', title: 'Votre adhésion est validée', body: 'Bienvenue ! Votre e-Pass est disponible.', link: '/pass' };
      await notify(tx, row.userId, notice);
      return { row, notice, referral: await noticeForReferrer(tx, row.userId) };
    });
    await push(done.row.userId, done.notice);
    if (done.referral) await push(done.referral.referrerId, done.referral.notice);
    await sendMail(done.row.email, 'Votre adhésion ADP est validée', `Bonjour ${done.row.firstName},\n\nLe bureau a validé votre adhésion (${planName(done.row.plan)}). Elle est valable jusqu'au ${done.row.expiresAt}. Votre e-Pass vous attend dans l'application.`);
    return { expiresAt: done.row.expiresAt };
  });

  app.post('/memberships/:id/reject', async (request) => {
    const { id } = idParam.parse(request.params);
    const { reason } = z.object({ reason: z.string().trim().min(3).max(1000) }).parse(request.body);
    const { rows } = await db.query<{ userId: string; email: string; firstName: string; paid: boolean }>(
      `UPDATE memberships m SET status = 'rejected', rejection_reason = $2, reviewed_by = $3, reviewed_at = NOW() FROM users u
       WHERE m.id = $1 AND u.id = m.user_id AND m.status IN ('submitted','paymentConfirmed','pendingReview') RETURNING m.user_id AS "userId", u.email, u.first_name AS "firstName", m.paid_at IS NOT NULL AS paid`, [id, reason, request.userId]);
    if (!rows[0]) throw new AppError(409, 'membership_not_ready', 'Cette demande a déjà été traitée.');
    const notice: Notice = { kind: 'membership', title: "Votre demande d'adhésion", body: `Elle n'a pas été acceptée : ${reason}`, link: '/membership' };
    await notify(db, rows[0].userId, notice);
    await push(rows[0].userId, notice);
    await sendMail(rows[0].email, "Votre demande d'adhésion ADP", `Bonjour ${rows[0].firstName},\n\nLe bureau n'a pas accepté votre demande pour la raison suivante :\n${reason}\n\nVous pouvez la corriger et la renvoyer depuis l'application.`);
    return { refundNeeded: rows[0].paid };
  });

  app.get('/members', async (request) => {
    const { q } = z.object({ q: z.string().trim().max(80).default('') }).parse(request.query);
    const { rows } = await db.query(
      `SELECT u.id, TRIM(u.first_name || ' ' || u.last_name) AS name, u.email, u.country, u.role, u.directory_blocked AS "directoryBlocked", u.created_at AS "createdAt",
        EXISTS (SELECT 1 FROM memberships m WHERE m.user_id = u.id AND m.status = 'active') AS "isMember", (SELECT COUNT(*)::int FROM users i WHERE i.referred_by = u.id) AS invited
       FROM users u WHERE u.deleted_at IS NULL AND CONCAT_WS(' ', u.first_name, u.last_name, u.email, u.country) ILIKE $1 ORDER BY u.created_at DESC LIMIT 100`, [`%${q.replace(/[\\%_]/g, '\\$&')}%`]);
    return rows;
  });
  app.put('/members/:id/role', async (request) => {
    const { id } = idParam.parse(request.params);
    const { role } = z.object({ role: z.enum(['member', 'editor', 'admin']) }).parse(request.body);
    if (id === request.userId) throw new AppError(409, 'own_role', 'Demandez à un autre administrateur de changer votre rôle.');
    await db.query('UPDATE users SET role = $2 WHERE id = $1 AND deleted_at IS NULL', [id, role]);
    return { ok: true };
  });
  app.put('/members/:id/directory', async (request) => {
    const { blocked } = z.object({ blocked: z.boolean() }).parse(request.body);
    await db.query('UPDATE users SET directory_blocked = $2 WHERE id = $1', [idParam.parse(request.params).id, blocked]);
    return { ok: true };
  });

  app.get('/messages', async () => (await db.query('SELECT id, topic, name, email, body, handled_at AS "handledAt", created_at AS "createdAt" FROM messages ORDER BY handled_at IS NOT NULL, created_at DESC LIMIT 200')).rows);
  app.post('/messages/:id/handled', async (request) => { await db.query('UPDATE messages SET handled_at = NOW() WHERE id = $1', [idParam.parse(request.params).id]); return { ok: true }; });

  app.get('/reports', async () => (await db.query(
    `SELECT p.id, p.reason, p.created_at AS "createdAt", p.reported_id AS "reportedId", TRIM(a.first_name || ' ' || a.last_name) AS "reportedName", TRIM(b.first_name || ' ' || b.last_name) AS "reporterName", a.directory_blocked AS "directoryBlocked"
     FROM profile_reports p JOIN users a ON a.id = p.reported_id JOIN users b ON b.id = p.reporter_id WHERE p.resolved_at IS NULL ORDER BY p.created_at LIMIT 200`)).rows);
  app.post('/reports/:id/resolve', async (request) => {
    const { hideProfile } = z.object({ hideProfile: z.boolean() }).parse(request.body);
    const { rows } = await db.query<{ reportedId: string }>('UPDATE profile_reports SET resolved_at = NOW() WHERE id = $1 RETURNING reported_id AS "reportedId"', [idParam.parse(request.params).id]);
    if (hideProfile && rows[0]) await db.query('UPDATE users SET directory_blocked = TRUE WHERE id = $1', [rows[0].reportedId]);
    return { ok: true };
  });

  app.post('/payments/check', async () => reconcilePending());

  app.get('/export/:kind', async (request, reply) => {
    const { kind } = z.object({ kind: z.enum(['members', 'donations']) }).parse(request.params);
    const { rows } = await db.query(kind === 'members'
      ? `SELECT u.last_name AS "Nom", u.first_name AS "Prénom", u.email AS "E-mail", u.country AS "Pays", m.plan AS "Formule", REPLACE((m.amount_cents / 100.0)::numeric(12,2)::text, '.', ',') AS "Montant (EUR)", m.paid_at AS "Payée le",
           CASE WHEN m.paid_offline THEN 'Hors ligne' ELSE 'HelloAsso' END AS "Paiement", m.helloasso_order_id AS "Commande HelloAsso", m.expires_at::text AS "Valable jusqu'au"
         FROM memberships m JOIN users u ON u.id = m.user_id WHERE m.status = 'active' ORDER BY u.last_name`
      : `SELECT d.created_at AS "Date", REPLACE((d.amount_cents / 100.0)::numeric(12,2)::text, '.', ',') AS "Montant (EUR)", p.title AS "Projet", d.donor_email AS "E-mail", CASE WHEN d.anonymous THEN 'Oui' ELSE 'Non' END AS "Anonyme", d.helloasso_order_id AS "Commande HelloAsso"
         FROM donations d LEFT JOIN projects p ON p.id = d.project_id WHERE d.status = 'confirmed' ORDER BY d.created_at DESC`);
    return reply.type('text/csv; charset=utf-8').header('content-disposition', `attachment; filename="adp-${kind}.csv"`).send(csv(rows));
  });
}
