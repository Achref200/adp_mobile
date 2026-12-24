import { createPublicKey } from 'node:crypto';
import jwt from 'jsonwebtoken';
import { env, features } from '../config/env.js';
import { AppError } from '../types/api.js';

/** Google and Apple both sign their identity tokens with keys published at a fixed address. */
type Provider = { name: 'Google' | 'Apple'; keysUrl: string; issuers: [string, ...string[]]; audiences: string[] };
const providers: Record<'google' | 'apple', Provider> = {
  google: { name: 'Google', keysUrl: 'https://www.googleapis.com/oauth2/v3/certs', issuers: ['https://accounts.google.com', 'accounts.google.com'], audiences: env.GOOGLE_CLIENT_IDS },
  apple: { name: 'Apple', keysUrl: 'https://appleid.apple.com/auth/keys', issuers: ['https://appleid.apple.com'], audiences: env.APPLE_CLIENT_IDS },
};

export type Identity = { sub: string; email: string; emailVerified: boolean; firstName: string; lastName: string; audience: string };
type KeySet = { keys: Map<string, string>; at: number };
const cache = new Map<string, KeySet>();

async function signingKey(provider: Provider, kid: string): Promise<string> {
  const known = cache.get(provider.keysUrl);
  const cached = known?.keys.get(kid);
  if (cached && Date.now() - known!.at < 3_600_000) return cached;
  // An unknown key may simply be new, so reload, but at most once a minute.
  if (known && !cached && Date.now() - known.at < 60_000) throw new Error('Unknown signing key.');
  const response = await fetch(provider.keysUrl, { signal: AbortSignal.timeout(5000) }).catch(() => null);
  if (!response?.ok) throw new AppError(502, 'identity_provider_unavailable', `${provider.name} ne répond pas. Réessayez dans un instant.`);
  const { keys } = (await response.json()) as { keys: Array<{ kid: string }> };
  const fresh = new Map(keys.map((key) => [key.kid, createPublicKey({ key: key as never, format: 'jwk' }).export({ type: 'spki', format: 'pem' }).toString()]));
  cache.set(provider.keysUrl, { keys: fresh, at: Date.now() });
  const key = fresh.get(kid);
  if (!key) throw new Error('Unknown signing key.');
  return key;
}

export async function verifyIdentity(kind: 'google' | 'apple', idToken: string): Promise<Identity> {
  const provider = providers[kind];
  if (!features[kind]) throw new AppError(503, `${kind}_unavailable`, `La connexion ${provider.name} n'est pas encore activée.`);
  try {
    const kid = jwt.decode(idToken, { complete: true })?.header.kid;
    if (!kid) throw new Error('Malformed token.');
    const claims = jwt.verify(idToken, await signingKey(provider, kid), {
      algorithms: ['RS256'], issuer: provider.issuers, audience: provider.audiences as [string, ...string[]], clockTolerance: 60,
    }) as { sub?: string; aud: string; email?: string; email_verified?: boolean | string; given_name?: string; family_name?: string };
    if (!claims.sub || !claims.email) throw new Error('Missing claims.');
    return {
      sub: claims.sub, email: claims.email.toLowerCase(), emailVerified: claims.email_verified === true || claims.email_verified === 'true',
      firstName: claims.given_name ?? '', lastName: claims.family_name ?? '', audience: claims.aud,
    };
  } catch (error) {
    if (error instanceof AppError) throw error;
    throw new AppError(401, 'identity_invalid', `La connexion ${provider.name} n'a pas pu être vérifiée. Réessayez.`);
  }
}

// Apple requires the link between the person and the app to be revoked when the account is deleted.
const appleRevocable = Boolean(env.APPLE_TEAM_ID && env.APPLE_KEY_ID && env.APPLE_PRIVATE_KEY);
function appleSecret(clientId: string): string {
  return jwt.sign({}, env.APPLE_PRIVATE_KEY!.replace(/\\n/g, '\n'), {
    algorithm: 'ES256', keyid: env.APPLE_KEY_ID, issuer: env.APPLE_TEAM_ID, audience: 'https://appleid.apple.com', subject: clientId, expiresIn: '5m',
  });
}

/** Returns `clientId:token`, or null when the revocation key is not configured. */
export async function exchangeAppleCode(code: string, clientId: string): Promise<string | null> {
  if (!appleRevocable) return null;
  const body = new URLSearchParams({ client_id: clientId, client_secret: appleSecret(clientId), code, grant_type: 'authorization_code' });
  const response = await fetch('https://appleid.apple.com/auth/token', { method: 'POST', body, signal: AbortSignal.timeout(8000) }).catch(() => null);
  if (!response?.ok) return null;
  const { refresh_token: token } = (await response.json()) as { refresh_token?: string };
  return token ? `${clientId}:${token}` : null;
}

export async function revokeApple(stored: string): Promise<void> {
  if (!appleRevocable) return;
  const split = stored.indexOf(':');
  const clientId = stored.slice(0, split);
  const body = new URLSearchParams({ client_id: clientId, client_secret: appleSecret(clientId), token: stored.slice(split + 1), token_type_hint: 'refresh_token' });
  const response = await fetch('https://appleid.apple.com/auth/revoke', { method: 'POST', body, signal: AbortSignal.timeout(8000) }).catch(() => null);
  if (!response?.ok) console.error('[Apple] Token revocation failed.', response?.status);
}
