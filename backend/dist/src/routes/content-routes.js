import { randomUUID } from 'node:crypto';
import { z } from 'zod';
import { db } from '../config/database.js';
import { env, features } from '../config/env.js';
import { optionalUserId, requireAdmin, requireAuth, requireEditor } from '../middleware/auth.js';
import * as content from '../repositories/content.js';
import { plans } from '../services/plans.js';
import { findReferrer } from '../services/referral.js';
import { AppError } from '../types/api.js';
const typeParam = z.object({ type: z.enum(['news', 'projects', 'events']) });
const itemParam = typeParam.extend({ id: z.string().uuid() });
const idParam = z.object({ id: z.string().uuid() });
/** The first bytes say what the file really is, whatever its name claims. */
function imageType(bytes) {
    if (bytes.subarray(0, 3).equals(Buffer.from([0xff, 0xd8, 0xff])))
        return 'image/jpeg';
    if (bytes.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])))
        return 'image/png';
    if (bytes.subarray(0, 4).toString('latin1') === 'RIFF' && bytes.subarray(8, 12).toString('latin1') === 'WEBP')
        return 'image/webp';
    return null;
}
export async function contentRoutes(app) {
    /** What is really switched on, so the app never shows a button that cannot work. */
    app.get('/config', async () => ({
        payments: features.payments, monthlyDonations: Boolean(env.HELLOASSO_DONATION_FORM_URL), googleClientId: env.GOOGLE_CLIENT_IDS[0] ?? null, apple: features.apple, passwordReset: features.email,
        plans, contact: { email: env.CONTACT_EMAIL ?? null, phone: env.CONTACT_PHONE ?? null }, webUrl: env.APP_ORIGIN[0] ?? null,
    }));
    app.get('/stats', async () => {
        const { rows } = await db.query(`SELECT (SELECT COUNT(DISTINCT m.user_id)::int FROM memberships m JOIN users u ON u.id = m.user_id AND u.deleted_at IS NULL WHERE m.status = 'active' AND m.expires_at >= CURRENT_DATE) AS members,
              (SELECT COUNT(*)::int FROM projects WHERE status = 'published' AND stage = 'ongoing') AS "activeProjects",
              (SELECT COUNT(DISTINCT LOWER(country))::int FROM users WHERE deleted_at IS NULL AND country NOT IN ('', '-', '—')) AS countries`);
        return rows[0];
    });
    for (const type of ['news', 'projects', 'events'])
        app.get(`/${type}`, async (request) => content.published(type, await optionalUserId(request)));
    app.post('/events/:id/registration', { preHandler: requireAuth }, async (request) => {
        const { id } = idParam.parse(request.params);
        const { rows } = await db.query(`SELECT 1 FROM events WHERE id = $1 AND status = 'published' AND registration_open AND COALESCE(ends_at, starts_at) > NOW()`, [id]);
        if (!rows.length)
            throw new AppError(409, 'registration_closed', 'Les inscriptions à cet événement sont fermées.');
        await db.query('INSERT INTO event_registrations (event_id, user_id) VALUES ($1,$2) ON CONFLICT DO NOTHING', [id, request.userId]);
        return { registered: true };
    });
    app.delete('/events/:id/registration', { preHandler: requireAuth }, async (request) => {
        await db.query('DELETE FROM event_registrations WHERE event_id = $1 AND user_id = $2', [idParam.parse(request.params).id, request.userId]);
        return { registered: false };
    });
    app.get('/referrals/:code', { config: { rateLimit: { max: 20, timeWindow: '1 minute' } } }, async (request) => {
        const referrer = await findReferrer(request.params.code);
        if (!referrer)
            throw new AppError(404, 'referral_unknown', 'Ce code ne correspond à aucun membre. Vérifiez les 6 caractères.');
        return { firstName: referrer.firstName, lastInitial: referrer.lastInitial };
    });
    app.get('/media/:id', async (request, reply) => {
        const { rows } = await db.query('SELECT content_type AS "contentType", bytes FROM media WHERE id = $1', [idParam.parse(request.params).id]);
        if (!rows[0])
            throw new AppError(404, 'media_not_found', 'Image introuvable.');
        return reply.header('cache-control', 'public, max-age=31536000, immutable').header('x-content-type-options', 'nosniff').type(rows[0].contentType).send(Buffer.from(rows[0].bytes));
    });
    // Team area
    app.post('/content/media', { preHandler: requireEditor, bodyLimit: 4_200_000 }, async (request, reply) => {
        const { data } = z.object({ data: z.string().min(100) }).parse(request.body);
        const bytes = Buffer.from(data, 'base64');
        const contentType = imageType(bytes);
        if (!contentType)
            throw new AppError(400, 'image_invalid', 'Choisissez une photo JPEG, PNG ou WebP.');
        if (bytes.length > 3_000_000)
            throw new AppError(413, 'image_too_large', 'Cette photo dépasse 3 Mo.');
        const id = randomUUID();
        await db.query('INSERT INTO media (id, owner_id, content_type, bytes) VALUES ($1,$2,$3,$4)', [id, request.userId, contentType, bytes]);
        return reply.code(201).send({ url: `/v1/media/${id}` });
    });
    app.get('/content/:type', { preHandler: requireEditor }, async (request) => content.managed(typeParam.parse(request.params).type, request.userId, request.role));
    app.post('/content/:type', { preHandler: requireEditor }, async (request, reply) => reply.code(201).send(await content.save(typeParam.parse(request.params).type, request.body, request)));
    app.put('/content/:type/:id', { preHandler: requireEditor }, async (request) => { const { type, id } = itemParam.parse(request.params); return content.save(type, request.body, request, id); });
    app.delete('/content/:type/:id', { preHandler: requireEditor }, async (request) => { const { type, id } = itemParam.parse(request.params); await content.remove(type, id, request.userId, request.role); return { ok: true }; });
    app.post('/content/:type/:id/submit', { preHandler: requireEditor }, async (request) => { const { type, id } = itemParam.parse(request.params); await content.submit(type, id, request.userId, request.role); return { ok: true }; });
    app.post('/content/:type/:id/publish', { preHandler: requireAdmin }, async (request) => {
        const { type, id } = itemParam.parse(request.params);
        const { notify } = z.object({ notify: z.boolean().default(false) }).parse(request.body ?? {});
        await content.publish(type, id, request.userId, notify);
        return { ok: true };
    });
    app.post('/content/:type/:id/reject', { preHandler: requireAdmin }, async (request) => {
        const { type, id } = itemParam.parse(request.params);
        const { reason } = z.object({ reason: z.string().trim().min(3).max(1000) }).parse(request.body);
        await content.reject(type, id, request.userId, reason);
        return { ok: true };
    });
    app.post('/content/:type/:id/unpublish', { preHandler: requireAdmin }, async (request) => { const { type, id } = itemParam.parse(request.params); await content.unpublish(type, id); return { ok: true }; });
}
