import { randomBytes, randomInt, randomUUID } from 'node:crypto';
import bcrypt from 'bcryptjs';
import { db, type Queryable } from '../config/database.js';
import { env } from '../config/env.js';
import { closeAllSessions } from '../services/token-service.js';
import type { ApiUser } from '../types/api.js';

export const userColumns = `id, first_name AS "firstName", last_name AS "lastName", email, country, directory_visible AS "directoryVisible",
  role, interests, referral_code AS "referralCode", created_at AS "createdAt"`;

export async function findUser(id: string): Promise<ApiUser | null> {
  const { rows } = await db.query<ApiUser>(`SELECT ${userColumns} FROM users WHERE id = $1 AND deleted_at IS NULL`, [id]);
  return rows[0] ?? null;
}

export async function findByEmail(email: string): Promise<{ id: string; passwordHash: string; emailVerified: boolean } | null> {
  const { rows } = await db.query('SELECT id, password_hash AS "passwordHash", email_verified AS "emailVerified" FROM users WHERE email = $1 AND deleted_at IS NULL', [email.toLowerCase()]);
  return rows[0] ?? null;
}

// No 0/O, 1/I/L: the code is read aloud and typed by hand.
const alphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
const newCode = () => Array.from({ length: 6 }, () => alphabet[randomInt(alphabet.length)]).join('');

/** Every account has a code. Older accounts receive theirs the first time it is needed. */
export async function referralCode(userId: string): Promise<string> {
  for (let attempt = 0; attempt < 5; attempt += 1) {
    const { rows } = await db.query<{ code: string }>(
      `UPDATE users SET referral_code = COALESCE(referral_code, $2) WHERE id = $1
       AND (referral_code IS NOT NULL OR NOT EXISTS (SELECT 1 FROM users WHERE referral_code = $2)) RETURNING referral_code AS code`, [userId, newCode()]);
    if (rows[0]) return rows[0].code;
  }
  throw new Error('No free referral code.');
}

export type NewUser = {
  firstName: string; lastName: string; email: string; country: string; password?: string; interests?: string[];
  googleSub?: string; appleSub?: string; emailVerified?: boolean; referredBy?: string | null;
};

export async function createUser(source: Queryable, input: NewUser): Promise<string> {
  const id = randomUUID();
  const hash = await bcrypt.hash(input.password ?? randomBytes(32).toString('hex'), 12);
  await source.query(
    `INSERT INTO users (id, first_name, last_name, email, country, password_hash, interests, google_sub, apple_sub, email_verified, referred_by, referred_at, role)
     VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11::uuid, CASE WHEN $11::uuid IS NULL THEN NULL ELSE NOW() END, $12)`,
    [id, input.firstName, input.lastName, input.email.toLowerCase(), input.country, hash, input.interests ?? [], input.googleSub ?? null, input.appleSub ?? null,
      input.emailVerified ?? false, input.referredBy ?? null, input.emailVerified && env.ADMIN_EMAILS.includes(input.email.toLowerCase()) ? 'admin' : 'member']);
  return id;
}

/**
 * Removes everything that identifies the person. The bare amounts of dues and
 * donations stay, without a name, for the association's accounts.
 */
export async function eraseUser(userId: string): Promise<void> {
  await db.transaction(async (tx) => {
    for (const sql of [
      'DELETE FROM networking_requests WHERE requester_id = $1 OR recipient_id = $1',
      'DELETE FROM profile_reports WHERE reporter_id = $1 OR reported_id = $1',
      'DELETE FROM user_blocks WHERE user_id = $1 OR blocked_id = $1',
      'DELETE FROM networking_profiles WHERE user_id = $1',
      'DELETE FROM notifications WHERE user_id = $1',
      'DELETE FROM device_tokens WHERE user_id = $1',
      'DELETE FROM event_registrations WHERE user_id = $1',
      'DELETE FROM messages WHERE user_id = $1',
      'DELETE FROM consents WHERE user_id = $1',
      'DELETE FROM password_resets WHERE user_id = $1',
      'UPDATE users SET referred_by = NULL, referred_at = NULL WHERE referred_by = $1',
      "UPDATE memberships SET djerba_connection = NULL, motivation = NULL, status = CASE WHEN status = 'active' THEN 'expired'::membership_status ELSE status END WHERE user_id = $1",
      'UPDATE donations SET donor_email = NULL, user_id = NULL WHERE user_id = $1',
      `UPDATE users SET email = 'supprime-' || id || '@invalid', first_name = 'Compte', last_name = 'supprimé', country = '-', password_hash = '-', google_sub = NULL,
       apple_sub = NULL, apple_refresh_token = NULL, referral_code = NULL, referred_by = NULL, interests = '{}', directory_visible = FALSE, role = 'member', deleted_at = NOW() WHERE id = $1`,
    ]) await tx.query(sql, [userId]);
    await closeAllSessions(tx, userId);
  });
}
