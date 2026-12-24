import type { FastifyRequest } from 'fastify';
import { db } from '../config/database.js';
import { verifyAccessToken } from '../services/token-service.js';
import { AppError, type Role } from '../types/api.js';

declare module 'fastify' { interface FastifyRequest { userId: string; role: Role } }

function bearer(request: FastifyRequest): string | null {
  const header = request.headers.authorization;
  return header?.startsWith('Bearer ') ? verifyAccessToken(header.slice(7)) : null;
}

/** The role is read from the database each time, so a removed right or a deleted account stops at once. */
async function load(userId: string): Promise<Role | null> {
  const { rows } = await db.query<{ role: Role }>('SELECT role FROM users WHERE id = $1 AND deleted_at IS NULL', [userId]);
  return rows[0]?.role ?? null;
}

export async function requireAuth(request: FastifyRequest): Promise<void> {
  const userId = bearer(request);
  const role = userId ? await load(userId) : null;
  if (!userId || !role) throw new AppError(401, 'unauthorized', 'Connectez-vous pour continuer.');
  request.userId = userId;
  request.role = role;
}

export async function requireEditor(request: FastifyRequest): Promise<void> {
  await requireAuth(request);
  if (request.role === 'member') throw new AppError(403, 'forbidden', "Cet espace est réservé à l'équipe ADP.");
}

export async function requireAdmin(request: FastifyRequest): Promise<void> {
  await requireAuth(request);
  if (request.role !== 'admin') throw new AppError(403, 'forbidden', 'Cette action est réservée aux administrateurs.');
}

/** Visitors are welcome: returns the user when signed in, otherwise null. */
export async function optionalUserId(request: FastifyRequest): Promise<string | null> {
  const userId = bearer(request);
  return userId && (await load(userId)) ? userId : null;
}
