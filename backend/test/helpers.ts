import assert from 'node:assert/strict';
import { buildApp } from '../src/app.js';
import { db } from '../src/config/database.js';

export const app = await buildApp({ logger: false });
let visitor = 0;
type Options = { token?: string; body?: unknown; status?: number; headers?: Record<string, string> };

/** Each call comes from its own address, so the rate limits do not interfere. */
export async function call(method: 'GET' | 'POST' | 'PUT' | 'PATCH' | 'DELETE', url: string, { token, body, status = 200, headers = {} }: Options = {}): Promise<any> {
  const response = await app.inject({
    method, url, payload: body as object | undefined,
    headers: { 'x-forwarded-for': `10.0.${(visitor += 1) >> 8}.${visitor & 255}`, ...(token ? { authorization: `Bearer ${token}` } : {}), ...headers },
  });
  assert.equal(response.statusCode, status, `${method} ${url} → ${response.statusCode} ${response.body.slice(0, 400)}`);
  return String(response.headers['content-type']).includes('json') ? response.json() : response.body;
}

export async function person(firstName: string, options: { role?: string; referralCode?: string } = {}) {
  const session = await call('POST', '/v1/auth/register', { status: 201, body: { firstName, lastName: 'Test', email: `${firstName.toLowerCase()}@adp.test`, country: 'France', password: 'mot-de-passe-long', referralCode: options.referralCode } });
  if (options.role) await db.query('UPDATE users SET role = $2 WHERE id = $1', [session.user.id, options.role]);
  return { token: session.accessToken as string, refresh: session.refreshToken as string, id: session.user.id as string, code: session.user.referralCode as string };
}
