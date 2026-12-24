import { createHmac, timingSafeEqual } from 'node:crypto';
import { db, type Queryable } from '../config/database.js';
import { env } from '../config/env.js';
import { AppError } from '../types/api.js';
import { HelloAssoClient, type CheckoutIntent } from './helloasso-client.js';
import { notify, push, type Notice } from './notifier.js';

export type PaymentKind = 'donation' | 'membership';
export type PaymentState = { kind: PaymentKind; status: 'pending' | 'confirmed' | 'cancelled'; amountCents: number; projectTitle: string | null };
export const helloAsso = new HelloAssoClient();

// A reference is the record's id plus our signature. It lets a visitor follow
// their own donation without an account, and nobody else's.
const sign = (value: string) => createHmac('sha256', env.EPASS_SIGNING_SECRET).update(`payment:${value}`).digest('base64url').slice(0, 27);
export function paymentRef(kind: PaymentKind, id: string): string {
  const value = `${kind === 'donation' ? 'd' : 'm'}_${id}`;
  return `${value}.${sign(value)}`;
}
export function readRef(ref: string): { kind: PaymentKind; id: string } {
  const [value = '', signature = ''] = ref.split('.');
  const expected = sign(value);
  if (signature.length !== expected.length || !timingSafeEqual(Buffer.from(signature), Buffer.from(expected))) throw new AppError(404, 'payment_not_found', 'Paiement introuvable.');
  return { kind: value.startsWith('d_') ? 'donation' : 'membership', id: value.slice(2) };
}

type Verdict = { state: 'pending' | 'refunded' } | { state: 'paid'; orderId: string };

/** What HelloAsso says about an intent. Exported for tests. */
export function judge(checkout: CheckoutIntent, expectedCents: number): Verdict {
  const payments = checkout.order?.payments ?? [];
  const accepted = env.HELLOASSO_ENVIRONMENT === 'sandbox' ? ['Authorized', 'AuthorizedPreprod'] : ['Authorized'];
  const paid = payments.filter((payment) => accepted.includes(payment.state)).reduce((sum, payment) => sum + payment.amount, 0);
  if (checkout.order && paid >= expectedCents) return { state: 'paid', orderId: String(checkout.order.id) };
  if (payments.length && payments.every((payment) => ['Refunded', 'Contested', 'Canceled'].includes(payment.state))) return { state: 'refunded' };
  if (paid > 0) throw new Error(`HelloAsso reports ${paid} cents where ${expectedCents} were expected.`);
  return { state: 'pending' };
}

type RecordRow = { id: string; intent: string | null; amountCents: number; status: string };
async function record(kind: PaymentKind, id: string): Promise<RecordRow> {
  const table = kind === 'donation' ? 'donations' : 'memberships';
  const { rows } = await db.query<RecordRow>(`SELECT id, helloasso_checkout_intent_id AS intent, amount_cents AS "amountCents", status::text AS status FROM ${table} WHERE id = $1`, [id]);
  if (!rows[0]) throw new AppError(404, 'payment_not_found', 'Paiement introuvable.');
  return rows[0];
}

/**
 * The single place where a payment becomes real. The browser return and the
 * webhook only say "look again": the answer always comes from HelloAsso.
 */
export async function reconcile(kind: PaymentKind, id: string, notifiedIntent?: string): Promise<void> {
  const current = await record(kind, id);
  const intent = notifiedIntent ?? current.intent;
  if (!intent) return;
  const checkout = await helloAsso.getCheckout(intent);
  // Someone may pay an earlier payment page than the last one we opened: accept it only if it carries our own reference.
  if (intent !== current.intent && checkout.metadata?.ref !== paymentRef(kind, id)) return;
  const verdict = judge(checkout, current.amountCents);
  if (verdict.state === 'pending') return;
  const notices: Array<[string, Notice]> = [];
  await db.transaction(async (tx) => {
    const tell = async (userId: string, notice: Notice) => { await notify(tx, userId, notice); notices.push([userId, notice]); };
    if (kind === 'donation') await settleDonation(tx, id, verdict, tell);
    else if (verdict.state === 'paid') {
      const { rows } = await tx.query<{ userId: string }>(
        `UPDATE memberships SET status = 'paymentConfirmed', paid_at = NOW(), helloasso_order_id = $2
         WHERE id = $1 AND status = 'submitted' RETURNING user_id AS "userId"`, [id, verdict.orderId]);
      if (rows[0]) await tell(rows[0].userId, { kind: 'membership', title: 'Cotisation reçue', body: "Merci ! Le bureau vérifie maintenant votre demande d'adhésion.", link: '/membership' });
    }
  });
  await Promise.all(notices.map(([userId, notice]) => push(userId, notice)));
}

async function settleDonation(tx: Queryable, id: string, verdict: Exclude<Verdict, { state: 'pending' }>, tell: (userId: string, notice: Notice) => Promise<void>) {
  type Row = { userId: string | null; projectId: string | null; amountCents: number };
  const back = 'RETURNING user_id AS "userId", project_id AS "projectId", amount_cents AS "amountCents"';
  if (verdict.state === 'paid') {
    const { rows } = await tx.query<Row>(`UPDATE donations SET status = 'confirmed', helloasso_order_id = $2 WHERE id = $1 AND status = 'pending' ${back}`, [id, verdict.orderId]);
    if (!rows[0]) return;
    if (rows[0].projectId) await tx.query('UPDATE projects SET raised_cents = raised_cents + $2 WHERE id = $1', [rows[0].projectId, rows[0].amountCents]);
    if (rows[0].userId) await tell(rows[0].userId, { kind: 'donation', title: 'Don confirmé', body: 'Merci pour votre soutien. HelloAsso vous envoie la confirmation par e-mail.', link: '/donations' });
    return;
  }
  const { rows } = await tx.query<Row & { was: string }>(
    `UPDATE donations d SET status = 'cancelled' FROM (SELECT id, status::text AS was FROM donations WHERE id = $1 FOR UPDATE) o
     WHERE d.id = o.id AND o.was IN ('pending','confirmed') RETURNING d.project_id AS "projectId", d.amount_cents AS "amountCents", o.was`, [id]);
  if (rows[0]?.was === 'confirmed' && rows[0].projectId) {
    await tx.query('UPDATE projects SET raised_cents = GREATEST(0, raised_cents - $2) WHERE id = $1', [rows[0].projectId, rows[0].amountCents]);
  }
}

export async function paymentState(kind: PaymentKind, id: string): Promise<PaymentState> {
  const current = await record(kind, id);
  const { rows } = kind === 'donation'
    ? await db.query<{ title: string }>('SELECT p.title FROM donations d JOIN projects p ON p.id = d.project_id WHERE d.id = $1', [id])
    : { rows: [] };
  const status = kind === 'donation'
    ? (current.status === 'confirmed' ? 'confirmed' : current.status === 'pending' ? 'pending' : 'cancelled')
    : (['paymentConfirmed', 'pendingReview', 'active', 'expired'].includes(current.status) ? 'confirmed' : current.status === 'rejected' ? 'cancelled' : 'pending');
  return { kind, status, amountCents: current.amountCents, projectTitle: rows[0]?.title ?? null };
}

/** Payments started in the last three days that HelloAsso has not confirmed to us yet. */
export async function reconcilePending(): Promise<{ checked: number; failed: number }> {
  const { rows } = await db.query<{ kind: PaymentKind; id: string }>(
    `SELECT 'donation' AS kind, id FROM donations WHERE status = 'pending' AND helloasso_checkout_intent_id IS NOT NULL AND created_at > NOW() - INTERVAL '3 days'
     UNION ALL SELECT 'membership', id FROM memberships WHERE status = 'submitted' AND helloasso_checkout_intent_id IS NOT NULL AND created_at > NOW() - INTERVAL '30 days' LIMIT 40`);
  let failed = 0;
  for (const row of rows) await reconcile(row.kind, row.id).catch((error) => { failed += 1; console.error('[Payments] Reconciliation failed.', row, error); });
  return { checked: rows.length, failed };
}

type WebhookBody = {
  eventType?: string; metadata?: Record<string, unknown>;
  data?: { checkoutIntentId?: string | number; order?: { id?: string | number; checkoutIntentId?: string | number }; id?: string | number };
};

/** Finds our record from any clue in the notification. The notification itself is never trusted. */
async function locate(body: WebhookBody): Promise<{ kind: PaymentKind; id: string } | null> {
  if (typeof body.metadata?.ref === 'string') {
    try { return readRef(body.metadata.ref); } catch { /* not ours */ }
  }
  const intent = body.data?.checkoutIntentId ?? body.data?.order?.checkoutIntentId;
  const order = body.data?.order?.id ?? (body.eventType === 'Order' ? body.data?.id : undefined);
  if (intent == null && order == null) return null;
  const { rows } = await db.query<{ kind: PaymentKind; id: string }>(
    `SELECT 'donation' AS kind, id FROM donations WHERE helloasso_checkout_intent_id = $1 OR helloasso_order_id = $2
     UNION ALL SELECT 'membership', id FROM memberships WHERE helloasso_checkout_intent_id = $1 OR helloasso_order_id = $2 LIMIT 1`,
    [intent == null ? null : String(intent), order == null ? null : String(order)]);
  return rows[0] ?? null;
}

export async function handleWebhook(eventId: string, body: WebhookBody): Promise<void> {
  const target = await locate(body);
  if (!target) return; // Another HelloAsso campaign of the association.
  await db.query('INSERT INTO helloasso_webhook_events (event_id, event_type, payload) VALUES ($1,$2,$3) ON CONFLICT (event_id) DO NOTHING',
    [eventId, String(body.eventType ?? 'unknown').slice(0, 80), JSON.stringify({ kind: target.kind, id: target.id })]);
  try {
    const intent = body.data?.checkoutIntentId ?? body.data?.order?.checkoutIntentId;
    await reconcile(target.kind, target.id, intent == null ? undefined : String(intent));
    await db.query('UPDATE helloasso_webhook_events SET processed_at = NOW(), processing_error = NULL WHERE event_id = $1', [eventId]);
  } catch (error) {
    await db.query('UPDATE helloasso_webhook_events SET processing_error = $2 WHERE event_id = $1', [eventId, error instanceof Error ? error.message : 'Unknown error']);
    throw error; // A non-200 answer makes HelloAsso send it again.
  }
}
