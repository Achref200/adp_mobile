import { createHash, createHmac, randomUUID, timingSafeEqual } from 'node:crypto';
import { z } from 'zod';
import { db } from '../config/database.js';
import { env, features } from '../config/env.js';
import { optionalUserId, requireAuth } from '../middleware/auth.js';
import { findUser } from '../repositories/users.js';
import { handleWebhook, helloAsso, paymentRef, paymentState, readRef, reconcile } from '../services/payments.js';
import { planName } from '../services/plans.js';
import { AppError } from '../types/api.js';
const client = z.enum(['app', 'web']).default('app');
const donationSchema = z.object({
    amountCents: z.number().int().min(100).max(10_000_000), anonymous: z.boolean().default(false), projectId: z.string().uuid().optional(),
    donorEmail: z.string().trim().email().max(255).optional(), client,
});
function returnUrls(request, ref, target) {
    const base = env.PUBLIC_API_URL ?? `https://${request.headers['x-forwarded-host'] ?? request.headers.host}`;
    return (result) => `${base.replace(/\/$/, '')}/v1/payments/return?${new URLSearchParams({ ref, client: target, result })}`;
}
export async function paymentRoutes(app) {
    /** No account needed. The e-mail is used for the receipt and the thank-you message. */
    app.post('/checkout/donations', { config: { rateLimit: { max: 10, timeWindow: '1 minute' } } }, async (request, reply) => {
        const input = donationSchema.parse(request.body);
        if (!features.payments)
            throw new AppError(503, 'payments_unavailable', "Le paiement en ligne n'est pas encore activé.");
        const userId = await optionalUserId(request);
        const user = userId ? await findUser(userId) : null;
        const email = input.donorEmail ?? user?.email;
        if (!email)
            throw new AppError(400, 'email_required', 'Indiquez un e-mail pour recevoir la confirmation.');
        let title;
        if (input.projectId) {
            const { rows } = await db.query("SELECT title FROM projects WHERE id = $1 AND status = 'published' AND stage <> 'completed'", [input.projectId]);
            if (!rows[0])
                throw new AppError(404, 'project_not_found', 'Ce projet ne reçoit plus de dons.');
            title = rows[0].title;
        }
        const id = randomUUID();
        const ref = paymentRef('donation', id);
        const checkout = await helloAsso.createCheckout({
            amountCents: input.amountCents, itemName: title ? `Don - ${title}` : "Don à l'Association Djerba Project", containsDonation: true,
            payer: { firstName: user?.firstName, lastName: user?.lastName, email }, metadata: { ref }, returnUrl: returnUrls(request, ref, input.client),
        });
        await db.query("INSERT INTO donations (id, user_id, project_id, donor_email, anonymous, amount_cents, frequency, status, helloasso_checkout_intent_id) VALUES ($1,$2,$3,$4,$5,$6,'oneOff','pending',$7)", [id, userId, input.projectId ?? null, email, input.anonymous, input.amountCents, checkout.id]);
        return reply.code(201).send({ ref, checkoutUrl: checkout.redirectUrl });
    });
    /** Monthly donations use the association's HelloAsso form, which handles the renewals. */
    app.get('/checkout/monthly', async () => {
        if (!env.HELLOASSO_DONATION_FORM_URL)
            throw new AppError(503, 'monthly_unavailable', "Le don mensuel n'est pas encore activé.");
        return { checkoutUrl: env.HELLOASSO_DONATION_FORM_URL };
    });
    app.post('/checkout/memberships', { preHandler: requireAuth }, async (request, reply) => {
        const { membershipId, ...input } = z.object({ membershipId: z.string().uuid(), client }).parse(request.body);
        const ref = paymentRef('membership', membershipId);
        const { rows: [owned] } = await db.query('SELECT 1 FROM memberships WHERE id = $1 AND user_id = $2', [membershipId, request.userId]);
        if (!owned)
            throw new AppError(404, 'membership_not_found', "Demande d'adhésion introuvable.");
        if (!features.payments)
            throw new AppError(503, 'payments_unavailable', "Le paiement en ligne n'est pas encore activé.");
        await reconcile('membership', membershipId); // Never offer to pay twice.
        const { rows } = await db.query('SELECT plan, amount_cents AS "amountCents", status::text AS status FROM memberships WHERE id = $1', [membershipId]);
        if (rows[0].status !== 'submitted')
            throw new AppError(409, 'membership_not_payable', "Cette demande n'attend pas de paiement.");
        const user = await findUser(request.userId);
        const checkout = await helloAsso.createCheckout({
            amountCents: rows[0].amountCents, itemName: `Adhésion ADP - ${planName(rows[0].plan)}`, containsDonation: false,
            payer: { firstName: user?.firstName, lastName: user?.lastName, email: user?.email }, metadata: { ref }, returnUrl: returnUrls(request, ref, input.client),
        });
        await db.query('UPDATE memberships SET helloasso_checkout_intent_id = $2 WHERE id = $1', [membershipId, checkout.id]);
        return reply.code(201).send({ ref, checkoutUrl: checkout.redirectUrl });
    });
    app.get('/payments/:ref', { config: { rateLimit: { max: 60, timeWindow: '1 minute' } } }, async (request) => {
        const { kind, id } = readRef(request.params.ref);
        let state = await paymentState(kind, id);
        if (state.status === 'pending') {
            await reconcile(kind, id);
            state = await paymentState(kind, id);
        }
        return state;
    });
    /** HelloAsso brings the browser here, and this page hands over to the app. */
    app.get('/payments/return', async (request, reply) => {
        const query = z.object({ ref: z.string().regex(/^[\w.-]{10,120}$/), client, result: z.enum(['success', 'cancelled', 'error']).default('success') }).parse(request.query);
        const search = `ref=${encodeURIComponent(query.ref)}&result=${query.result}`;
        if (query.client === 'web' && env.APP_ORIGIN[0])
            return reply.redirect(`${env.APP_ORIGIN[0].replace(/\/$/, '')}/payment-return?${search}`);
        const target = `${env.APP_SCHEME}://app/payment-return?${search}`;
        const heading = query.result === 'success' ? 'Merci !' : query.result === 'cancelled' ? 'Paiement annulé' : "Le paiement n'a pas abouti";
        const line = query.result === 'success' ? "Revenez dans l'application pour voir la confirmation." : "Revenez dans l'application pour réessayer.";
        return reply.type('text/html; charset=utf-8').header('cache-control', 'no-store').send(`<!doctype html><html lang="fr"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>ADP</title>
<style>body{margin:0;min-height:100vh;display:grid;place-content:center;gap:12px;padding:24px;text-align:center;font:17px/1.5 system-ui,sans-serif;background:#f4f8f7;color:#0b2a30}h1{margin:0;font-size:28px}p{margin:0}a{margin-top:12px;padding:15px 24px;border-radius:14px;background:#0a5a63;color:#fff;font-weight:600;text-decoration:none}</style>
<h1>${heading}</h1><p>${line}</p><a href="${target}">Revenir dans l'application</a><script>location.href=${JSON.stringify(target)}</script></html>`);
    });
    app.post('/helloasso/webhook', { config: { rawBody: true } }, async (request) => {
        const raw = typeof request.rawBody === 'string' ? request.rawBody : JSON.stringify(request.body ?? {});
        if (env.HELLOASSO_WEBHOOK_SECRET) {
            const received = Buffer.from(String(request.headers['x-ha-signature'] ?? ''));
            const expected = Buffer.from(createHmac('sha256', env.HELLOASSO_WEBHOOK_SECRET).update(raw).digest('hex'));
            if (received.length !== expected.length || !timingSafeEqual(received, expected))
                throw new AppError(401, 'invalid_webhook', 'Invalid signature.');
        }
        if (features.payments && request.body && typeof request.body === 'object')
            await handleWebhook(createHash('sha256').update(raw).digest('hex'), request.body);
        return { ok: true }; // HelloAsso repeats the notification for anything but a 200.
    });
}
