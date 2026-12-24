import assert from 'node:assert/strict';
import { generateKeyPairSync } from 'node:crypto';
import test, { after } from 'node:test';
import jwt from 'jsonwebtoken';
import { db } from '../src/config/database.js';
import { app, call, person } from './helpers.js';

const { privateKey, publicKey } = generateKeyPairSync('rsa', { modulusLength: 2048 });
const other = generateKeyPairSync('rsa', { modulusLength: 2048 }).privateKey;
globalThis.fetch = (async () => new Response(JSON.stringify({ keys: [{ ...publicKey.export({ format: 'jwk' }), kid: 'k1' }] }))) as typeof fetch;
const token = (claims: object, options: { aud?: string; key?: typeof privateKey; kid?: string; iss?: string } = {}) =>
  jwt.sign({ email_verified: true, given_name: 'Ines', family_name: 'Test', ...claims }, options.key ?? privateKey, { algorithm: 'RS256', keyid: options.kid ?? 'k1', issuer: options.iss ?? 'https://accounts.google.com', audience: options.aud ?? 'web-id', expiresIn: '5m' });
const google = (idToken: string, status = 200, extra = {}) => call('POST', '/v1/auth/google', { body: { idToken, ...extra }, status });
after(async () => { await app.close(); await db.close(); });

test('Google: new account with a referral, then the same account again', async () => {
  const guide = await person('Guide');
  const first = await google(token({ sub: 'g1', email: 'Ines@adp.test' }), 200, { referralCode: guide.code });
  assert.deepEqual([first.isNew, first.user.firstName, first.user.country], [true, 'Ines', '']);
  assert.equal((await call('GET', '/v1/me/referral', { token: guide.token })).people.length, 1);
  const again = await google(token({ sub: 'g1', email: 'ines@adp.test' }, { aud: 'ios-id' }));
  assert.deepEqual([again.isNew, again.user.id], [false, first.user.id]);
  assert.equal((await call('PATCH', '/v1/me', { token: again.accessToken, body: { country: 'Canada' } })).country, 'Canada');
});

test('tokens for another app, another issuer, another key or an unverified e-mail are refused', async () => {
  const claims = { sub: 'g2', email: 'x@adp.test' };
  await google(token(claims, { aud: 'someone-else' }), 401);
  await google(token(claims, { iss: 'https://evil.test' }), 401);
  await google(token(claims, { key: other }), 401);
  await google(token(claims, { kid: 'unknown' }), 401);
  await google(token({ ...claims, email_verified: false }), 401);
  await google('not-a-token-but-long-enough', 401);
});

test('signing in with Google evicts whoever registered the address first', async () => {
  const squatter = await person('Victime');
  const owner = await google(token({ sub: 'g3', email: 'victime@adp.test' }));
  assert.equal(owner.user.id, squatter.id);
  await call('POST', '/v1/auth/refresh', { body: { refreshToken: squatter.refresh }, status: 401 });
  await call('POST', '/v1/auth/login', { body: { email: 'victime@adp.test', password: 'mot-de-passe-long' }, status: 401 });
});

test('the president becomes administrator through a verified sign-in only', async () => {
  const claimed = await person('President');
  assert.equal((await call('GET', '/v1/me', { token: claimed.token })).role, 'member');
  assert.equal((await google(token({ sub: 'g4', email: 'president@adp.test' }))).user.role, 'admin');
});

test('Apple: the name sent by the phone is kept at the first sign-in', async () => {
  const idToken = token({ sub: 'a1', email: 'relay@privaterelay.appleid.com', email_verified: 'true', given_name: undefined, family_name: undefined }, { iss: 'https://appleid.apple.com', aud: 'app.bundle' });
  const session = await call('POST', '/v1/auth/apple', { body: { idToken, firstName: 'Hedi', lastName: 'Test' } });
  assert.deepEqual([session.isNew, session.user.firstName], [true, 'Hedi']);
});
