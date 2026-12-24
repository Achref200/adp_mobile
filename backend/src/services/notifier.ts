import jwt from 'jsonwebtoken';
import { db, type Queryable } from '../config/database.js';
import { env, features } from '../config/env.js';

/** `kind` matches the switches in the app settings. */
export type Notice = { kind: 'membership' | 'donation' | 'news' | 'events' | 'network' | 'referral'; title: string; body: string; link?: string };

/** Writes the in-app notification. Call `push` after the transaction has committed. */
export async function notify(source: Queryable, userId: string, notice: Notice): Promise<void> {
  await source.query('INSERT INTO notifications (user_id, type, title, body, link) VALUES ($1,$2,$3,$4,$5)', [userId, notice.kind, notice.title, notice.body, notice.link ?? null]);
}

export async function notifyEveryone(source: Queryable, notice: Notice): Promise<void> {
  await source.query('INSERT INTO notifications (user_id, type, title, body, link) SELECT id, $1, $2, $3, $4 FROM users WHERE deleted_at IS NULL', [notice.kind, notice.title, notice.body, notice.link ?? null]);
}

let access: { token: string; expiresAt: number } | undefined;
async function firebase(): Promise<{ token: string; project: string }> {
  const account = JSON.parse(env.FIREBASE_SERVICE_ACCOUNT!) as { project_id: string; client_email: string; private_key: string };
  if (!access || access.expiresAt < Date.now() + 60_000) {
    const assertion = jwt.sign({ scope: 'https://www.googleapis.com/auth/firebase.messaging' }, account.private_key, {
      algorithm: 'RS256', issuer: account.client_email, audience: 'https://oauth2.googleapis.com/token', expiresIn: '1h',
    });
    const response = await fetch('https://oauth2.googleapis.com/token', {
      method: 'POST', body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion }), signal: AbortSignal.timeout(8000),
    });
    if (!response.ok) throw new Error(`Firebase refused the service account (${response.status}).`);
    const body = (await response.json()) as { access_token: string; expires_in: number };
    access = { token: body.access_token, expiresAt: Date.now() + body.expires_in * 1000 };
  }
  return { token: access.token, project: account.project_id };
}

/** Sends to the phones that left this kind of notification on. Never throws. */
export async function push(target: string | 'everyone', notice: Notice): Promise<void> {
  if (!features.push) return;
  try {
    const { rows } = await db.query<{ token: string }>(
      `SELECT d.token FROM device_tokens d JOIN users u ON u.id = d.user_id
       WHERE u.deleted_at IS NULL AND ($1::uuid IS NULL OR d.user_id = $1::uuid) AND COALESCE(d.preferences->>$2, 'true') <> 'false'`,
      [target === 'everyone' ? null : target, notice.kind],
    );
    if (!rows.length) return;
    const { token, project } = await firebase();
    for (let start = 0; start < rows.length; start += 50) {
      await Promise.all(rows.slice(start, start + 50).map(async (device) => {
        const response = await fetch(`https://fcm.googleapis.com/v1/projects/${project}/messages:send`, {
          method: 'POST', signal: AbortSignal.timeout(8000),
          headers: { authorization: `Bearer ${token}`, 'content-type': 'application/json' },
          body: JSON.stringify({ message: { token: device.token, notification: { title: notice.title, body: notice.body }, data: { link: notice.link ?? '' } } }),
        });
        // 404 means the app was uninstalled.
        if (response.status === 404) await db.query('DELETE FROM device_tokens WHERE token = $1', [device.token]);
      }));
    }
  } catch (error) {
    console.error('[Push] Sending failed.', error instanceof Error ? error.message : error);
  }
}
