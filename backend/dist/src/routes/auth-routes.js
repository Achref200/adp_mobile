import { randomInt } from 'node:crypto';
import bcrypt from 'bcryptjs';
import { z } from 'zod';
import { db } from '../config/database.js';
import { env, features } from '../config/env.js';
import { requireAuth } from '../middleware/auth.js';
import { createUser, findByEmail, findUser, referralCode } from '../repositories/users.js';
import { sendMail } from '../services/mailer.js';
import { notify, push } from '../services/notifier.js';
import { exchangeAppleCode, verifyIdentity } from '../services/oidc.js';
import { joinedNotice, requireReferrer } from '../services/referral.js';
import { closeAllSessions, closeSession, openSession, rotateSession, sha256 } from '../services/token-service.js';
import { AppError } from '../types/api.js';
export const interestIds = ['education', 'environnement', 'patrimoine', 'sante', 'energie', 'economie', 'culture'];
const name = z.string().trim().min(1).max(100);
const email = z.string().trim().email().max(255);
const password = z.string().min(10).max(128);
const code = z.string().trim().max(20).optional();
const interests = z.array(z.enum(interestIds)).max(interestIds.length).optional();
const registerSchema = z.object({ firstName: name, lastName: name, email, country: z.string().trim().min(2).max(100), password, interests, referralCode: code });
const externalSchema = z.object({
    idToken: z.string().min(20).max(8192), authorizationCode: z.string().max(2048).optional(),
    firstName: z.string().trim().max(100).optional(), lastName: z.string().trim().max(100).optional(), referralCode: code,
});
/** Slows down password guessing. The counter is per server instance. */
const strict = { config: { rateLimit: { max: 10, timeWindow: '1 minute' } } };
// Compared against when the account does not exist, so the answer takes the same time.
const decoyHash = bcrypt.hashSync('no-such-account', 12);
async function session(userId, isNew = false) {
    await referralCode(userId);
    return { user: await findUser(userId), isNew, ...(await openSession(userId)) };
}
async function welcomeReferrer(referrerId, firstName) {
    if (!referrerId)
        return;
    const notice = joinedNotice(firstName);
    await notify(db, referrerId, notice);
    await push(referrerId, notice);
}
export async function authRoutes(app) {
    app.post('/register', strict, async (request, reply) => {
        const input = registerSchema.parse(request.body);
        if (await findByEmail(input.email))
            throw new AppError(409, 'email_taken', 'Un compte existe déjà avec cet e-mail. Connectez-vous, ou réinitialisez votre mot de passe.');
        const referrer = input.referralCode ? await requireReferrer(input.referralCode) : null;
        const userId = await createUser(db, { ...input, referredBy: referrer?.id });
        await welcomeReferrer(referrer?.id, input.firstName);
        return reply.code(201).send(await session(userId, true));
    });
    app.post('/login', strict, async (request) => {
        const input = z.object({ email, password: z.string().min(1).max(128) }).parse(request.body);
        const user = await findByEmail(input.email);
        const matches = await bcrypt.compare(input.password, user?.passwordHash ?? decoyHash);
        if (!user || !matches)
            throw new AppError(401, 'invalid_credentials', 'E-mail ou mot de passe incorrect.');
        return session(user.id);
    });
    for (const provider of ['google', 'apple']) {
        const column = `${provider}_sub`;
        app.post(`/${provider}`, strict, async (request) => {
            const input = externalSchema.parse(request.body);
            const identity = await verifyIdentity(provider, input.idToken);
            if (!identity.emailVerified)
                throw new AppError(401, 'email_unverified', "L'adresse e-mail de ce compte n'est pas vérifiée.");
            let isNew = false;
            const linked = await db.query(`SELECT id FROM users WHERE ${column} = $1 AND deleted_at IS NULL`, [identity.sub]);
            let userId = linked.rows[0]?.id;
            if (!userId) {
                const existing = await findByEmail(identity.email);
                if (existing) {
                    userId = existing.id;
                    await db.transaction(async (tx) => {
                        // Nobody proved they owned this address when the password was chosen. The person
                        // signing in now did, so the old password and its sessions stop working.
                        if (!existing.emailVerified) {
                            await tx.query("UPDATE users SET password_hash = '-' WHERE id = $1", [existing.id]);
                            await closeAllSessions(tx, existing.id);
                        }
                        await tx.query(`UPDATE users SET ${column} = $2, email_verified = TRUE WHERE id = $1`, [existing.id, identity.sub]);
                    });
                }
                else {
                    isNew = true;
                    const referrer = input.referralCode ? await requireReferrer(input.referralCode).catch(() => null) : null;
                    const firstName = (identity.firstName || input.firstName || identity.email.split('@')[0]).slice(0, 100);
                    userId = await createUser(db, {
                        firstName, lastName: (identity.lastName || input.lastName || '').slice(0, 100), email: identity.email, country: '', emailVerified: true,
                        referredBy: referrer?.id, ...(provider === 'google' ? { googleSub: identity.sub } : { appleSub: identity.sub }),
                    });
                    await welcomeReferrer(referrer?.id, firstName);
                }
            }
            if (env.ADMIN_EMAILS.includes(identity.email))
                await db.query("UPDATE users SET role = 'admin' WHERE id = $1 AND email = $2", [userId, identity.email]);
            if (provider === 'apple' && input.authorizationCode) {
                const token = await exchangeAppleCode(input.authorizationCode, identity.audience).catch(() => null);
                if (token)
                    await db.query('UPDATE users SET apple_refresh_token = $2 WHERE id = $1', [userId, token]);
            }
            return session(userId, isNew);
        });
    }
    app.post('/refresh', async (request) => {
        const { refreshToken } = z.object({ refreshToken: z.string().min(20).max(200) }).parse(request.body);
        const next = await rotateSession(refreshToken);
        if (!next)
            throw new AppError(401, 'invalid_session', 'Votre session a expiré. Reconnectez-vous.');
        return next;
    });
    app.post('/logout', async (request) => {
        const body = z.object({ refreshToken: z.string().min(20).max(200).optional(), deviceToken: z.string().max(4096).optional() }).parse(request.body ?? {});
        if (body.refreshToken)
            await closeSession(body.refreshToken);
        if (body.deviceToken)
            await db.query('DELETE FROM device_tokens WHERE token = $1', [body.deviceToken]);
        return { ok: true };
    });
    app.post('/forgot-password', { config: { rateLimit: { max: 4, timeWindow: '10 minutes' } } }, async (request, reply) => {
        const input = z.object({ email }).parse(request.body);
        if (!features.email)
            throw new AppError(503, 'email_unavailable', "L'envoi d'e-mails n'est pas encore activé. Écrivez à l'équipe ADP pour retrouver votre accès.");
        const user = await findByEmail(input.email);
        if (user) {
            const value = String(randomInt(1_000_000)).padStart(6, '0');
            await db.query(`INSERT INTO password_resets (user_id, code_hash, expires_at) VALUES ($1,$2, NOW() + INTERVAL '20 minutes')
         ON CONFLICT (user_id) DO UPDATE SET code_hash = EXCLUDED.code_hash, attempts = 0, expires_at = EXCLUDED.expires_at`, [user.id, sha256(`${user.id}:${value}`)]);
            await sendMail(input.email, `${value} : votre code ADP`, `Votre code pour choisir un nouveau mot de passe est ${value}. Il est valable 20 minutes.\n\nSi vous n'avez rien demandé, ignorez ce message.`);
        }
        return reply.code(202).send({ accepted: true }); // Same answer whether the account exists or not.
    });
    app.post('/reset-password', strict, async (request) => {
        const input = z.object({ email, code: z.string().regex(/^\d{6}$/), password }).parse(request.body);
        const wrong = new AppError(400, 'reset_code_invalid', 'Ce code est incorrect ou expiré. Demandez-en un nouveau.');
        const user = await findByEmail(input.email);
        if (!user)
            throw wrong;
        // The attempt is counted before the comparison, so parallel guesses cannot exceed five.
        const { rows } = await db.query('UPDATE password_resets SET attempts = attempts + 1 WHERE user_id = $1 AND attempts < 5 AND expires_at > NOW() RETURNING code_hash AS hash', [user.id]);
        if (rows[0]?.hash !== sha256(`${user.id}:${input.code}`))
            throw wrong;
        const hash = await bcrypt.hash(input.password, 12);
        await db.transaction(async (tx) => {
            await tx.query('UPDATE users SET password_hash = $2, email_verified = TRUE WHERE id = $1', [user.id, hash]);
            await tx.query('DELETE FROM password_resets WHERE user_id = $1', [user.id]);
            await closeAllSessions(tx, user.id);
        });
        return session(user.id);
    });
    app.post('/change-password', { ...strict, preHandler: requireAuth }, async (request) => {
        const input = z.object({ current: z.string().max(128), password }).parse(request.body);
        const { rows } = await db.query('SELECT password_hash AS hash FROM users WHERE id = $1', [request.userId]);
        if (!await bcrypt.compare(input.current, rows[0].hash))
            throw new AppError(400, 'invalid_credentials', 'Le mot de passe actuel est incorrect.');
        await db.query('UPDATE users SET password_hash = $2 WHERE id = $1', [request.userId, await bcrypt.hash(input.password, 12)]);
        await closeAllSessions(db, request.userId);
        return openSession(request.userId);
    });
}
