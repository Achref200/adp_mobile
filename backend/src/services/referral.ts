import { db, type Queryable } from '../config/database.js';
import { AppError } from '../types/api.js';
import { notify, push, type Notice } from './notifier.js';

export type Referrer = { id: string; firstName: string; lastInitial: string };
export const normalizeCode = (value: string) => value.trim().toUpperCase().replace(/[^A-Z0-9]/g, '');

/** Only a first name and an initial are shown, never the e-mail address. */
export async function findReferrer(code: string): Promise<Referrer | null> {
  const { rows } = await db.query<Referrer>(
    'SELECT id, first_name AS "firstName", LEFT(last_name, 1) AS "lastInitial" FROM users WHERE referral_code = $1 AND deleted_at IS NULL', [normalizeCode(code)]);
  return rows[0] ?? null;
}

export async function requireReferrer(code: string): Promise<Referrer> {
  const referrer = await findReferrer(code);
  if (!referrer) throw new AppError(404, 'referral_unknown', 'Ce code ne correspond à aucun membre. Vérifiez les 6 caractères.');
  return referrer;
}

export function joinedNotice(firstName: string): Notice {
  return { kind: 'referral', title: `${firstName} vous a rejoint`, body: 'Votre invitation a fonctionné : un nouveau compte ADP a été créé avec votre code.', link: '/referral' };
}

/** A person can add one referrer, once, before their first membership is accepted. */
export async function attachReferrer(userId: string, code: string): Promise<Referrer> {
  const referrer = await requireReferrer(code);
  if (referrer.id === userId) throw new AppError(409, 'referral_self', "C'est votre propre code. Entrez celui de la personne qui vous a invité.");
  const { rows } = await db.query<{ firstName: string }>(
    `UPDATE users u SET referred_by = $2, referred_at = NOW()
     WHERE u.id = $1 AND u.referred_by IS NULL
       AND NOT EXISTS (SELECT 1 FROM users r WHERE r.id = $2 AND r.referred_by = $1)
       AND NOT EXISTS (SELECT 1 FROM memberships m WHERE m.user_id = $1 AND m.status IN ('active','expired'))
     RETURNING u.first_name AS "firstName"`, [userId, referrer.id]);
  if (!rows[0]) throw new AppError(409, 'referral_closed', "Un parrain ne peut être ajouté qu'une fois, avant la première adhésion.");
  const notice = joinedNotice(rows[0].firstName);
  await notify(db, referrer.id, notice);
  await push(referrer.id, notice);
  return referrer;
}

/** Called when a membership is accepted: the referrer learns the invitation went all the way. */
export async function noticeForReferrer(source: Queryable, userId: string): Promise<{ referrerId: string; notice: Notice } | null> {
  const { rows } = await source.query<{ referrerId: string; firstName: string; first: boolean }>(
    `SELECT u.referred_by AS "referrerId", u.first_name AS "firstName", (SELECT COUNT(*) FROM memberships m WHERE m.user_id = u.id AND m.status IN ('active','expired')) = 1 AS first
     FROM users u JOIN users r ON r.id = u.referred_by AND r.deleted_at IS NULL WHERE u.id = $1`, [userId]);
  if (!rows[0]?.first) return null;
  const notice: Notice = { kind: 'referral', title: `${rows[0].firstName} est maintenant adhérent·e`, body: "Merci d'avoir fait grandir l'association.", link: '/referral' };
  await notify(source, rows[0].referrerId, notice);
  return { referrerId: rows[0].referrerId, notice };
}
