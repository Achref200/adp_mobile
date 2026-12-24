import assert from 'node:assert/strict';
import test, { after } from 'node:test';
import { db } from '../src/config/database.js';
import { payerFor } from '../src/services/helloasso-client.js';
import { app, call, person } from './helpers.js';

// A stand-in for HelloAsso, with the request and answer shapes of its documentation.
const intents = new Map<number, any>();
const sent: any[] = [];
let nextId = 100;
let refusePayer = false;
globalThis.fetch = (async (url: string, init: RequestInit = {}) => {
  const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status });
  if (url.endsWith('/oauth2/token')) return json({ access_token: 'token', expires_in: '1800' });
  assert.ok(url.startsWith('https://api.helloasso.com/v5/organizations/adp/checkout-intents'), url);
  if (init.method === 'POST') {
    const body = JSON.parse(String(init.body));
    sent.push(body);
    if (refusePayer && body.payer) return json({ errors: [] }, 400);
    intents.set(++nextId, { id: nextId, metadata: body.metadata });
    return json({ id: nextId, redirectUrl: `https://www.helloasso.com/pay/${nextId}` });
  }
  return json(intents.get(Number(url.split('/').pop())));
}) as typeof fetch;
const pay = (id: number, amount: number, state = 'Authorized') => { intents.get(id).order = { id: id * 10, payments: [{ id: id * 7, amount, state }] }; };
after(async () => { await app.close(); await db.close(); });

async function onlineProject() {
  const admin = await person(`Projet${nextId}`, { role: 'admin' });
  const { id } = await call('POST', '/v1/content/projects', { token: admin.token, status: 201, body: { title: 'Écoles', category: 'Éducation', summary: 'Équiper les écoles.', location: 'Djerba', stage: 'ongoing', progress: 0 } });
  await call('POST', `/v1/content/projects/${id}/publish`, { token: admin.token, body: {} });
  return id;
}
const raised = async (id: string) => (await call('GET', '/v1/projects')).find((project: any) => project.id === id).raisedCents;

test('a visitor gives without an account, and only HelloAsso can confirm it', async () => {
  const projectId = await onlineProject();
  await call('POST', '/v1/checkout/donations', { body: { amountCents: 2500, projectId }, status: 400 });
  const { ref, checkoutUrl } = await call('POST', '/v1/checkout/donations', { body: { amountCents: 2500, projectId, donorEmail: 'visiteur@adp.test' }, status: 201 });
  const id = nextId;
  assert.equal(checkoutUrl, `https://www.helloasso.com/pay/${id}`);
  const request = sent.at(-1);
  assert.deepEqual([request.totalAmount, request.initialAmount, request.containsDonation], [2500, 2500, true]);
  for (const key of ['backUrl', 'errorUrl', 'returnUrl']) assert.ok(request[key].startsWith('https://api.adp.test/v1/payments/return?ref='), request[key]);

  const page = await call('GET', new URL(request.returnUrl).pathname + new URL(request.returnUrl).search);
  assert.match(page, /adp:\/\/app\/payment-return\?ref=/);
  assert.equal((await call('GET', `/v1/payments/${ref}`)).status, 'pending'); // The return page proves nothing.
  await call('GET', `/v1/payments/${ref.slice(0, -2)}xx`, { status: 404 });
  assert.equal(await raised(projectId), 0);

  pay(id, 2500);
  assert.deepEqual(await call('GET', `/v1/payments/${ref}`), { kind: 'donation', status: 'confirmed', amountCents: 2500, projectTitle: 'Écoles' });
  await call('GET', `/v1/payments/${ref}`);
  assert.equal(await raised(projectId), 2500); // Counted once.

  // A refund arrives as a notification that carries only the order number.
  intents.get(id).order.payments[0].state = 'Refunded';
  await call('POST', '/v1/helloasso/webhook', { body: { eventType: 'Payment', data: { id: 1, state: 'Refunded', order: { id: id * 10, formType: 'Checkout' } } } });
  assert.equal(await raised(projectId), 0);
  assert.equal((await call('GET', `/v1/payments/${ref}`)).status, 'cancelled');
});

test('a forged or partial payment is never confirmed', async () => {
  const { ref } = await call('POST', '/v1/checkout/donations', { body: { amountCents: 9000, donorEmail: 'v@adp.test' }, status: 201 });
  const id = nextId;
  await call('POST', '/v1/helloasso/webhook', { body: { eventType: 'Payment', metadata: { ref }, data: { state: 'Authorized', amount: 9000 } } });
  assert.equal((await call('GET', `/v1/payments/${ref}`)).status, 'pending');
  pay(id, 100);
  await call('POST', '/v1/helloasso/webhook', { body: { eventType: 'Payment', metadata: { ref }, data: { state: 'Authorized' } }, status: 500 });
  const { rows } = await db.query('SELECT status::text AS status FROM donations WHERE helloasso_checkout_intent_id = $1', [String(id)]);
  assert.equal(rows[0].status, 'pending');
  const admin = await person('Alerte', { role: 'admin' });
  assert.equal((await call('GET', '/v1/admin/overview', { token: admin.token })).paymentAlerts, 1);
  await call('POST', '/v1/helloasso/webhook', { body: { eventType: 'Form', data: { formType: 'Donation' } } }); // Not ours: ignored.
});

test('membership dues: paid by webhook, not payable twice, then waiting for the review', async () => {
  const member = await person('Cotise');
  const stranger = await person('Etranger');
  const { id: membershipId } = await call('POST', '/v1/memberships', { token: member.token, status: 201, body: { plan: 'family', djerbaConnection: 'Erriadh' } });
  await call('POST', '/v1/checkout/memberships', { token: stranger.token, body: { membershipId }, status: 404 });
  const first = await call('POST', '/v1/checkout/memberships', { token: member.token, body: { membershipId, client: 'web' }, status: 201 });
  const firstIntent = nextId;
  assert.deepEqual([sent.at(-1).totalAmount, sent.at(-1).containsDonation], [5000, false]);
  const back = await app.inject({ method: 'GET', url: new URL(sent.at(-1).returnUrl).pathname + new URL(sent.at(-1).returnUrl).search });
  assert.equal(back.statusCode, 302);
  assert.ok(String(back.headers.location).startsWith('https://adp.test/payment-return?ref='));

  await call('POST', '/v1/checkout/memberships', { token: member.token, body: { membershipId }, status: 201 }); // Second page opened…
  pay(firstIntent, 5000); // …but the first one gets paid.
  await call('POST', '/v1/helloasso/webhook', { body: { eventType: 'Order', metadata: { ref: first.ref }, data: { id: firstIntent * 10, checkoutIntentId: firstIntent } } });
  const { membership } = await call('GET', '/v1/memberships/current', { token: member.token });
  assert.equal(membership.status, 'paymentConfirmed');
  await call('POST', '/v1/checkout/memberships', { token: member.token, body: { membershipId }, status: 409 });
});

test('payer names HelloAsso would refuse are left out, and a refusal is retried without them', async () => {
  assert.deepEqual(payerFor({ firstName: 'Leïla', lastName: "N'Guyen", email: 'a@b.fr' }), { firstName: 'Leïla', lastName: "N'Guyen", email: 'a@b.fr' });
  assert.deepEqual(payerFor({ firstName: 'Test', lastName: 'Aaaah', email: 'a@b.fr' }), { email: 'a@b.fr' });
  refusePayer = true;
  await call('POST', '/v1/checkout/donations', { body: { amountCents: 1000, donorEmail: 'v@adp.test' }, status: 201 });
  assert.equal(sent.at(-1).payer, undefined);
  refusePayer = false;
});
