import { createHmac, randomUUID, timingSafeEqual } from 'node:crypto';
import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { db } from '../config/database.js';
import { env } from '../config/env.js';
import { optionalUserId, requireAuth, requireEditor } from '../middleware/auth.js';
import { eraseUser, findUser, referralCode } from '../repositories/users.js';
import { sendMail } from '../services/mailer.js';
import { notify, push, type Notice } from '../services/notifier.js';
import { revokeApple } from '../services/oidc.js';
import { plans } from '../services/plans.js';
import { attachReferrer } from '../services/referral.js';
import { AppError } from '../types/api.js';
import { interestIds } from './auth-routes.js';

const idParam = z.object({ id: z.string().uuid() });
// Dates leave the database as text: a JavaScript date would shift with the server's time zone.
const membershipColumns = `id, plan, amount_cents AS "amountCents", status::text AS status, expires_at::text AS "expiresAt", submitted_at AS "submittedAt",
  paid_at AS "paidAt", reviewed_at AS "reviewedAt", rejection_reason AS "rejectionReason"`;
export type Membership = { id: string; plan: string; amountCents: number; status: string; expiresAt: string | null };

async function currentMembership(userId: string): Promise<Membership | null> {
  await db.query("UPDATE memberships SET status = 'expired' WHERE user_id = $1 AND status = 'active' AND expires_at < CURRENT_DATE", [userId]);
  // While a renewal is being processed, the pass that is still valid comes first.
  const { rows } = await db.query<Membership>(`SELECT ${membershipColumns} FROM memberships WHERE user_id = $1 ORDER BY (status = 'active') DESC, created_at DESC LIMIT 1`, [userId]);
  return rows[0] ?? null;
}

const passSignature = (claims: string) => createHmac('sha256', env.EPASS_SIGNING_SECRET).update(claims).digest('base64url');

export async function memberRoutes(app: FastifyInstance): Promise<void> {
  const auth = { preHandler: requireAuth };

  app.get('/me', auth, async (request) => { await referralCode(request.userId); return findUser(request.userId); });
  app.patch('/me', auth, async (request) => {
    const input = z.object({
      firstName: z.string().trim().min(1).max(100), lastName: z.string().trim().min(1).max(100), country: z.string().trim().min(2).max(100), interests: z.array(z.enum(interestIds)).max(interestIds.length),
    }).partial().parse(request.body);
    await db.query(
      'UPDATE users SET first_name = COALESCE($2, first_name), last_name = COALESCE($3, last_name), country = COALESCE($4, country), interests = COALESCE($5::text[], interests) WHERE id = $1',
      [request.userId, input.firstName ?? null, input.lastName ?? null, input.country ?? null, input.interests ?? null]);
    return findUser(request.userId);
  });
  app.delete('/me', auth, async (request) => {
    const { rows } = await db.query<{ token: string | null; admins: number }>(
      "SELECT apple_refresh_token AS token, (SELECT COUNT(*)::int FROM users WHERE role = 'admin' AND deleted_at IS NULL) AS admins FROM users WHERE id = $1", [request.userId]);
    if (request.role === 'admin' && rows[0].admins === 1) throw new AppError(409, 'last_admin', 'Vous êtes le seul administrateur. Nommez-en un autre avant de supprimer votre compte.');
    await eraseUser(request.userId);
    if (rows[0].token) await revokeApple(rows[0].token);
    return { deleted: true };
  });
  app.get('/me/export', auth, async (request) => {
    const one = async (sql: string) => (await db.query(sql, [request.userId])).rows;
    return {
      generatedAt: new Date().toISOString(), account: await findUser(request.userId),
      memberships: await one(`SELECT ${membershipColumns}, djerba_connection AS "djerbaConnection", motivation FROM memberships WHERE user_id = $1`),
      donations: await one('SELECT amount_cents AS "amountCents", frequency, anonymous, status, donor_email AS "email", created_at AS "createdAt" FROM donations WHERE user_id = $1'),
      directory: await one('SELECT city, sector, skills, updated_at AS "updatedAt" FROM networking_profiles WHERE user_id = $1'),
      events: await one('SELECT e.title, r.created_at AS "registeredAt" FROM event_registrations r JOIN events e ON e.id = r.event_id WHERE r.user_id = $1'),
      messages: await one('SELECT topic, body, created_at AS "createdAt" FROM messages WHERE user_id = $1'),
      notifications: await one('SELECT title, body, created_at AS "createdAt" FROM notifications WHERE user_id = $1'),
    };
  });

  // Membership
  app.get('/memberships/current', auth, async (request) => ({ membership: await currentMembership(request.userId) }));
  app.post('/memberships', auth, async (request, reply) => {
    const input = z.object({
      plan: z.enum(plans.map((plan) => plan.id) as [string, ...string[]]), djerbaConnection: z.string().trim().min(2).max(2000), motivation: z.string().trim().max(4000).optional(),
    }).parse(request.body);
    const amountCents = plans.find((plan) => plan.id === input.plan)!.amountCents;
    const { rows } = await db.query<Membership>(
      `INSERT INTO memberships (id, user_id, plan, amount_cents, djerba_connection, motivation, status, submitted_at)
       SELECT $1,$2::uuid,$3,$4,$5,$6,'submitted',NOW() WHERE NOT EXISTS (
         SELECT 1 FROM memberships WHERE user_id = $2::uuid AND (status IN ('submitted','paymentConfirmed','pendingReview') OR (status = 'active' AND expires_at > CURRENT_DATE + 60)))
       RETURNING ${membershipColumns}`, [randomUUID(), request.userId, input.plan, amountCents, input.djerbaConnection, input.motivation || null]);
    if (!rows[0]) throw new AppError(409, 'membership_exists', 'Vous avez déjà une adhésion en cours.');
    return reply.code(201).send(rows[0]);
  });
  /** Changing one's mind before paying. */
  app.delete('/memberships/:id', auth, async (request) => {
    const { rowCount } = await db.query("DELETE FROM memberships WHERE id = $1 AND user_id = $2 AND status = 'submitted' AND paid_at IS NULL RETURNING id", [idParam.parse(request.params).id, request.userId]);
    if (!rowCount) throw new AppError(409, 'membership_locked', 'Cette demande ne peut plus être annulée ici.');
    return { ok: true };
  });

  // e-Pass
  app.get('/me/e-pass', auth, async (request) => {
    const membership = await currentMembership(request.userId);
    if (membership?.status !== 'active' || !membership.expiresAt) throw new AppError(404, 'epass_unavailable', "L'e-Pass est disponible dès que votre adhésion est validée.");
    const claims = `${membership.id}.${request.userId}.${membership.expiresAt}`;
    return { memberId: membership.id, plan: membership.plan, validUntil: membership.expiresAt, qrPayload: `ADP1.${claims}.${passSignature(claims)}` };
  });
  /** For the team at the door of an event. */
  app.get('/e-pass/verify/:payload', { preHandler: requireEditor }, async (request) => {
    const [version, membershipId = '', userId = '', expiresAt = '', signature = ''] = (request.params as { payload: string }).payload.split('.');
    const expected = Buffer.from(passSignature(`${membershipId}.${userId}.${expiresAt}`));
    const received = Buffer.from(signature);
    if (version !== 'ADP1' || received.length !== expected.length || !timingSafeEqual(received, expected)) throw new AppError(400, 'invalid_pass', "Ce QR code n'est pas un e-Pass ADP.");
    const { rows } = await db.query<{ holder: string; plan: string; validUntil: string; valid: boolean }>(
      `SELECT u.first_name || ' ' || u.last_name AS holder, m.plan, m.expires_at::text AS "validUntil", (m.status = 'active' AND m.expires_at >= CURRENT_DATE AND u.deleted_at IS NULL) AS valid
       FROM memberships m JOIN users u ON u.id = m.user_id WHERE m.id = $1 AND m.user_id = $2`, [membershipId, userId]);
    if (!rows[0]) throw new AppError(404, 'pass_unknown', 'Cet e-Pass ne correspond à aucune adhésion.');
    return rows[0];
  });

  app.get('/donations', auth, async (request) => (await db.query(
    `SELECT d.id, d.amount_cents AS "amountCents", d.anonymous, d.status::text AS status, d.created_at AS "createdAt", p.title AS "projectTitle"
     FROM donations d LEFT JOIN projects p ON p.id = d.project_id WHERE d.user_id = $1 AND (d.status <> 'pending' OR d.created_at > NOW() - INTERVAL '1 hour') ORDER BY d.created_at DESC LIMIT 200`, [request.userId])).rows);

  // Referral
  app.get('/me/referral', auth, async (request) => {
    const code = await referralCode(request.userId);
    const { rows: people } = await db.query(
      `SELECT u.first_name AS "firstName", u.referred_at AS "joinedAt", EXISTS (SELECT 1 FROM memberships m WHERE m.user_id = u.id AND m.status IN ('active','expired')) AS "isMember"
       FROM users u WHERE u.referred_by = $1 AND u.deleted_at IS NULL ORDER BY u.referred_at DESC LIMIT 200`, [request.userId]);
    const { rows: mine } = await db.query(
      `SELECT r.first_name AS "firstName", LEFT(r.last_name, 1) AS "lastInitial",
        (u.referred_by IS NULL AND NOT EXISTS (SELECT 1 FROM memberships m WHERE m.user_id = u.id AND m.status IN ('active','expired'))) AS "canAdd"
       FROM users u LEFT JOIN users r ON r.id = u.referred_by WHERE u.id = $1`, [request.userId]);
    const { canAdd, ...referrer } = mine[0];
    return { code, link: env.APP_ORIGIN[0] ? `${env.APP_ORIGIN[0].replace(/\/$/, '')}/r/${code}` : null, people, referrer: referrer.firstName ? referrer : null, canAddReferrer: canAdd };
  });
  app.post('/me/referrer', { ...auth, config: { rateLimit: { max: 10, timeWindow: '1 minute' } } }, async (request) => {
    const referrer = await attachReferrer(request.userId, z.object({ code: z.string().trim().min(4).max(20) }).parse(request.body).code);
    return { firstName: referrer.firstName, lastInitial: referrer.lastInitial };
  });

  // Directory: invisible until the person switches it on
  app.get('/directory', auth, async (request) => {
    const query = z.object({ q: z.string().trim().max(80).optional() }).parse(request.query);
    const { rows } = await db.query(
      `SELECT u.id AS "userId", u.first_name AS "firstName", u.last_name AS "lastName", u.country, n.city, n.sector, n.skills,
        (SELECT r.status FROM networking_requests r WHERE r.requester_id = $1 AND r.recipient_id = u.id) AS "requestStatus"
       FROM networking_profiles n JOIN users u ON u.id = n.user_id
       WHERE u.directory_visible AND NOT u.directory_blocked AND u.deleted_at IS NULL AND u.id <> $1
         AND NOT EXISTS (SELECT 1 FROM user_blocks b WHERE (b.user_id = $1 AND b.blocked_id = u.id) OR (b.user_id = u.id AND b.blocked_id = $1))
         AND ($2::text IS NULL OR CONCAT_WS(' ', u.first_name, u.last_name, u.country, n.city, n.sector, ARRAY_TO_STRING(n.skills, ' ')) ILIKE $2)
       ORDER BY u.first_name, u.last_name LIMIT 100`, [request.userId, query.q ? `%${query.q.replace(/[\\%_]/g, '\\$&')}%` : null]);
    return rows;
  });
  app.get('/directory/me', auth, async (request) => {
    const { rows } = await db.query(
      `SELECT u.directory_visible AS visible, u.directory_blocked AS blocked, n.city, n.sector, COALESCE(n.skills, '{}') AS skills FROM users u LEFT JOIN networking_profiles n ON n.user_id = u.id WHERE u.id = $1`, [request.userId]);
    return rows[0];
  });
  app.put('/directory/me', auth, async (request) => {
    const input = z.object({ visible: z.boolean(), city: z.string().trim().max(100).nullish(), sector: z.string().trim().max(120).nullish(), skills: z.array(z.string().trim().min(1).max(60)).max(12) }).parse(request.body);
    await db.transaction(async (tx) => {
      await tx.query(
        `INSERT INTO networking_profiles (user_id, city, sector, skills) VALUES ($1,$2,$3,$4)
         ON CONFLICT (user_id) DO UPDATE SET city = EXCLUDED.city, sector = EXCLUDED.sector, skills = EXCLUDED.skills, updated_at = NOW()`, [request.userId, input.city || null, input.sector || null, input.skills]);
      await tx.query('UPDATE users SET directory_visible = $2 WHERE id = $1', [request.userId, input.visible]);
      await tx.query("INSERT INTO consents (user_id, purpose, granted) VALUES ($1, 'directory_visibility', $2)", [request.userId, input.visible]);
    });
    return { ok: true };
  });

  /** An accepted request shares both e-mail addresses. The app says so before each step. */
  app.get('/connections', auth, async (request) => (await db.query(
    `SELECT r.id, r.status, r.recipient_id = $1 AS incoming, r.created_at AS "createdAt", u.id AS "userId", u.first_name AS "firstName", u.last_name AS "lastName", u.country,
      CASE WHEN r.status = 'accepted' THEN u.email END AS email
     FROM networking_requests r JOIN users u ON u.id = CASE WHEN r.requester_id = $1 THEN r.recipient_id ELSE r.requester_id END
     WHERE (r.requester_id = $1 OR r.recipient_id = $1) AND u.deleted_at IS NULL AND NOT (r.status = 'declined' AND r.recipient_id = $1)
       AND NOT EXISTS (SELECT 1 FROM user_blocks b WHERE b.user_id = $1 AND b.blocked_id = u.id) ORDER BY r.created_at DESC LIMIT 200`, [request.userId])).rows);
  app.post('/connections', { ...auth, config: { rateLimit: { max: 20, timeWindow: '1 hour' } } }, async (request, reply) => {
    const { recipientId } = z.object({ recipientId: z.string().uuid() }).parse(request.body);
    const { rows } = await db.query<{ firstName: string; id: string | null }>(
      `WITH target AS (SELECT id FROM users u WHERE id = $2 AND id <> $1 AND directory_visible AND NOT directory_blocked AND deleted_at IS NULL
         AND NOT EXISTS (SELECT 1 FROM user_blocks b WHERE b.user_id = $2 AND b.blocked_id = $1)),
       added AS (INSERT INTO networking_requests (requester_id, recipient_id, status) SELECT $1::uuid, id, 'pending' FROM target ON CONFLICT DO NOTHING RETURNING id)
       SELECT (SELECT first_name FROM users WHERE id = $1) AS "firstName", (SELECT id FROM added) AS id FROM target`, [request.userId, recipientId]);
    if (!rows[0]) throw new AppError(404, 'profile_not_found', "Ce profil n'est plus visible dans l'annuaire.");
    if (rows[0].id) await tell(recipientId, { kind: 'network', title: `${rows[0].firstName} souhaite vous contacter`, body: "Acceptez pour échanger vos adresses e-mail, ou ignorez la demande.", link: '/directory/requests' });
    return reply.code(201).send({ status: 'pending' });
  });
  app.post('/connections/:id/:answer', auth, async (request) => {
    const { id, answer } = idParam.extend({ answer: z.enum(['accept', 'decline']) }).parse(request.params);
    const { rows } = await db.query<{ requesterId: string; firstName: string }>(
      `UPDATE networking_requests r SET status = $3 FROM users u WHERE r.id = $1 AND r.recipient_id = $2 AND r.status = 'pending' AND u.id = $2
       RETURNING r.requester_id AS "requesterId", u.first_name AS "firstName"`, [id, request.userId, answer === 'accept' ? 'accepted' : 'declined']);
    if (!rows[0]) throw new AppError(404, 'request_not_found', "Cette demande n'est plus en attente.");
    if (answer === 'accept') await tell(rows[0].requesterId, { kind: 'network', title: `${rows[0].firstName} a accepté votre demande`, body: 'Vous pouvez maintenant vous écrire par e-mail.', link: '/directory/requests' });
    return { ok: true };
  });
  app.post('/directory/:id/report', auth, async (request, reply) => {
    const { reason } = z.object({ reason: z.string().trim().min(3).max(1000) }).parse(request.body);
    await db.query('INSERT INTO profile_reports (reporter_id, reported_id, reason) SELECT $1, id, $3 FROM users WHERE id = $2', [request.userId, idParam.parse(request.params).id, reason]);
    return reply.code(201).send({ ok: true });
  });
  app.post('/directory/:id/block', auth, async (request) => {
    const { id } = idParam.parse(request.params);
    await db.query('INSERT INTO user_blocks (user_id, blocked_id) SELECT $1, id FROM users WHERE id = $2 ON CONFLICT DO NOTHING', [request.userId, id]);
    await db.query('DELETE FROM networking_requests WHERE (requester_id = $1 AND recipient_id = $2) OR (requester_id = $2 AND recipient_id = $1)', [request.userId, id]);
    return { ok: true };
  });

  // Notifications
  app.get('/notifications', auth, async (request) => (await db.query('SELECT id, type, title, body, link, read_at AS "readAt", created_at AS "createdAt" FROM notifications WHERE user_id = $1 ORDER BY created_at DESC LIMIT 100', [request.userId])).rows);
  app.post('/notifications/read', auth, async (request) => {
    const { id } = z.object({ id: z.string().uuid().optional() }).parse(request.body ?? {});
    await db.query('UPDATE notifications SET read_at = NOW() WHERE user_id = $1 AND read_at IS NULL AND ($2::uuid IS NULL OR id = $2::uuid)', [request.userId, id ?? null]);
    return { ok: true };
  });
  app.post('/devices', auth, async (request) => {
    const input = z.object({ token: z.string().min(20).max(255), platform: z.enum(['android', 'ios']), preferences: z.record(z.string().max(24), z.boolean()).default({}) }).parse(request.body);
    await db.query('INSERT INTO device_tokens (user_id, token, platform, preferences) VALUES ($1,$2,$3,$4) ON CONFLICT (token) DO UPDATE SET user_id = EXCLUDED.user_id, preferences = EXCLUDED.preferences', [request.userId, input.token, input.platform, JSON.stringify(input.preferences)]);
    return { ok: true };
  });

  /** One form for questions, volunteering, investment and award nominations. No payment is ever attached. */
  app.post('/messages', { config: { rateLimit: { max: 5, timeWindow: '10 minutes' } } }, async (request, reply) => {
    const input = z.object({
      topic: z.enum(['question', 'volunteering', 'investment', 'awards', 'summit', 'account']), name: z.string().trim().min(2).max(200), email: z.string().trim().email().max(255), body: z.string().trim().min(10).max(5000),
    }).parse(request.body);
    await db.query('INSERT INTO messages (user_id, topic, name, email, body) VALUES ($1,$2,$3,$4,$5)', [await optionalUserId(request), input.topic, input.name, input.email, input.body]);
    if (env.CONTACT_EMAIL) await sendMail(env.CONTACT_EMAIL, `[ADP] Nouveau message : ${input.topic}`, `${input.name} <${input.email}>\n\n${input.body}`);
    return reply.code(201).send({ ok: true });
  });
}

async function tell(userId: string, notice: Notice): Promise<void> {
  await notify(db, userId, notice);
  await push(userId, notice);
}
