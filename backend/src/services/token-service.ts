import { createHash, randomBytes, randomUUID } from 'node:crypto';
import jwt from 'jsonwebtoken';
import { db, type Queryable } from '../config/database.js';
import { env } from '../config/env.js';

export const sha256 = (value: string): string => createHash('sha256').update(value).digest('hex');

export function issueAccessToken(userId: string): string {
  return jwt.sign({ sub: userId, typ: 'access' }, env.JWT_ACCESS_SECRET, { expiresIn: '15m', algorithm: 'HS256' });
}

export function verifyAccessToken(token: string): string | null {
  try {
    const claims = jwt.verify(token, env.JWT_ACCESS_SECRET, { algorithms: ['HS256'] });
    return typeof claims === 'object' && claims.typ === 'access' && typeof claims.sub === 'string' ? claims.sub : null;
  } catch {
    return null;
  }
}

async function store(source: Queryable, userId: string): Promise<string> {
  const raw = randomBytes(48).toString('base64url');
  await source.query("INSERT INTO refresh_tokens (id, user_id, token_hash, expires_at) VALUES ($1,$2,$3, NOW() + INTERVAL '30 days')", [randomUUID(), userId, sha256(raw)]);
  return raw;
}

export async function openSession(userId: string): Promise<{ accessToken: string; refreshToken: string }> {
  return { accessToken: issueAccessToken(userId), refreshToken: await store(db, userId) };
}

/** Each refresh token works once. */
export async function rotateSession(raw: string): Promise<{ accessToken: string; refreshToken: string } | null> {
  return db.transaction(async (tx) => {
    const { rows } = await tx.query<{ userId: string }>(
      `UPDATE refresh_tokens t SET revoked_at = NOW() FROM users u
       WHERE t.token_hash = $1 AND t.revoked_at IS NULL AND t.expires_at > NOW() AND u.id = t.user_id AND u.deleted_at IS NULL
       RETURNING t.user_id AS "userId"`,
      [sha256(raw)],
    );
    if (!rows[0]) return null;
    return { accessToken: issueAccessToken(rows[0].userId), refreshToken: await store(tx, rows[0].userId) };
  });
}

export async function closeSession(raw: string): Promise<void> {
  await db.query('UPDATE refresh_tokens SET revoked_at = NOW() WHERE token_hash = $1 AND revoked_at IS NULL', [sha256(raw)]);
}

export async function closeAllSessions(source: Queryable, userId: string): Promise<void> {
  await source.query('UPDATE refresh_tokens SET revoked_at = NOW() WHERE user_id = $1 AND revoked_at IS NULL', [userId]);
}
