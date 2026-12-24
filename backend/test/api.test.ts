import assert from 'node:assert/strict';
import test, { after } from 'node:test';
import { db } from '../src/config/database.js';
import { app, call, person } from './helpers.js';

after(async () => { await app.close(); await db.close(); });

test('the schema can run again on an existing database without losing rows', async () => {
  const { SCHEMA_SQL } = await import('../src/config/schema.js');
  const { PGlite } = await import('@electric-sql/pglite');
  const lite = new PGlite('memory://');
  await lite.exec(SCHEMA_SQL);
  // A row as the previous version of the app wrote it: published, without a status.
  await lite.exec("ALTER TABLE news DROP COLUMN status; INSERT INTO news (title, excerpt, published) VALUES ('En ligne','x',TRUE), ('Brouillon','x',FALSE)");
  await lite.exec(SCHEMA_SQL);
  await lite.exec(SCHEMA_SQL);
  const { rows } = await lite.query('SELECT title, status FROM news ORDER BY title');
  assert.deepEqual(rows, [{ title: 'Brouillon', status: 'draft' }, { title: 'En ligne', status: 'published' }]);
  await lite.close();
});

test('sessions: refresh tokens work once, logout revokes, a password change closes the others', async () => {
  const user = await person('Session');
  const next = await call('POST', '/v1/auth/refresh', { body: { refreshToken: user.refresh } });
  await call('POST', '/v1/auth/refresh', { body: { refreshToken: user.refresh }, status: 401 });
  const changed = await call('POST', '/v1/auth/change-password', { token: user.token, body: { current: 'mot-de-passe-long', password: 'un-autre-mot-de-passe' } });
  await call('POST', '/v1/auth/refresh', { body: { refreshToken: next.refreshToken }, status: 401 });
  await call('POST', '/v1/auth/logout', { body: { refreshToken: changed.refreshToken } });
  await call('POST', '/v1/auth/refresh', { body: { refreshToken: changed.refreshToken }, status: 401 });
  await call('POST', '/v1/auth/login', { body: { email: 'session@adp.test', password: 'mot-de-passe-long' }, status: 401 });
  await call('POST', '/v1/auth/login', { body: { email: 'SESSION@adp.test', password: 'un-autre-mot-de-passe' } });
  await call('POST', '/v1/auth/forgot-password', { body: { email: 'session@adp.test' }, status: 503 }); // No SMTP: say so.
});

test('password reset: five wrong codes close the door', async () => {
  const { sha256 } = await import('../src/services/token-service.js');
  const user = await person('Reset');
  const arm = () => db.query("INSERT INTO password_resets (user_id, code_hash, expires_at) VALUES ($1,$2,NOW() + INTERVAL '5 minutes') ON CONFLICT (user_id) DO UPDATE SET attempts = 0", [user.id, sha256(`${user.id}:123456`)]);
  await arm();
  const attempt = (code: string, status: number) => call('POST', '/v1/auth/reset-password', { body: { email: 'reset@adp.test', code, password: 'nouveau-mot-de-passe' }, status });
  for (let i = 0; i < 5; i += 1) await attempt('000000', 400);
  await attempt('123456', 400);
  await arm();
  await attempt('123456', 200);
  await attempt('123456', 400);
});

test('referral: code at sign-up, one referrer, no loops, no e-mail leaked', async () => {
  const amel = await person('Amel');
  assert.match(amel.code, /^[A-HJKMNP-Z2-9]{6}$/);
  const preview = await call('GET', `/v1/referrals/${amel.code.toLowerCase()}`);
  assert.deepEqual(preview, { firstName: 'Amel', lastInitial: 'T' });
  await call('GET', '/v1/referrals/ZZZZZZ', { status: 404 });

  const sami = await person('Sami', { referralCode: ` ${amel.code.slice(0, 3)}-${amel.code.slice(3)} ` });
  const mine = await call('GET', '/v1/me/referral', { token: amel.token });
  assert.equal(mine.link, `https://adp.test/r/${amel.code}`);
  assert.deepEqual(mine.people.map((p: any) => [p.firstName, p.isMember]), [['Sami', false]]);
  assert.equal((await call('GET', '/v1/notifications', { token: amel.token }))[0].title, 'Sami vous a rejoint');

  const his = await call('GET', '/v1/me/referral', { token: sami.token });
  assert.equal(his.canAddReferrer, false);
  assert.equal(his.referrer.firstName, 'Amel');
  await call('POST', '/v1/me/referrer', { token: amel.token, body: { code: amel.code }, status: 409 });
  await call('POST', '/v1/me/referrer', { token: amel.token, body: { code: sami.code }, status: 409 });
  const nour = await person('Nour');
  await call('POST', '/v1/me/referrer', { token: nour.token, body: { code: amel.code } });
  await call('POST', '/v1/me/referrer', { token: nour.token, body: { code: sami.code }, status: 409 });
});

test('membership: server price, review, e-Pass, referral follow-up, renewal', async () => {
  const admin = await person('Bureau', { role: 'admin' });
  const guide = await person('Guide');
  const member = await person('Membre', { referralCode: guide.code });
  await call('GET', '/v1/me/e-pass', { token: member.token, status: 404 });
  const request = await call('POST', '/v1/memberships', { token: member.token, status: 201, body: { plan: 'individual', amountCents: 1, djerbaConnection: 'Midoun' } });
  assert.equal(request.amountCents, 3000);
  await call('POST', '/v1/memberships', { token: member.token, status: 409, body: { plan: 'family', djerbaConnection: 'Midoun' } });

  await call('GET', '/v1/admin/memberships', { token: member.token, status: 403 });
  await call('POST', `/v1/admin/memberships/${request.id}/approve`, { token: admin.token, body: {}, status: 409 }); // Not paid.
  await call('POST', `/v1/admin/memberships/${request.id}/approve`, { token: admin.token, body: { paidOffline: true } });
  await call('POST', `/v1/admin/memberships/${request.id}/approve`, { token: admin.token, body: { paidOffline: true }, status: 409 });

  const pass = await call('GET', '/v1/me/e-pass', { token: member.token });
  assert.match(pass.validUntil, /^\d{4}-\d{2}-\d{2}$/);
  await call('GET', `/v1/e-pass/verify/${pass.qrPayload}`, { token: member.token, status: 403 });
  const check = await call('GET', `/v1/e-pass/verify/${pass.qrPayload}`, { token: admin.token });
  assert.deepEqual([check.valid, check.holder], [true, 'Membre Test']);
  await call('GET', `/v1/e-pass/verify/${pass.qrPayload.slice(0, -3)}AAA`, { token: admin.token, status: 400 });
  assert.equal((await call('GET', '/v1/me/referral', { token: guide.token })).people[0].isMember, true);
  assert.match((await call('GET', '/v1/notifications', { token: guide.token }))[0].title, /adhérent/);

  // Renewal near the end adds a year to the current date of validity and keeps the pass meanwhile.
  await db.query('UPDATE memberships SET expires_at = CURRENT_DATE + 10 WHERE id = $1', [request.id]);
  const renewal = await call('POST', '/v1/memberships', { token: member.token, status: 201, body: { plan: 'individual', djerbaConnection: 'Midoun' } });
  assert.equal((await call('GET', '/v1/me/e-pass', { token: member.token })).memberId, request.id);
  await call('POST', `/v1/admin/memberships/${renewal.id}/approve`, { token: admin.token, body: { paidOffline: true } });
  const { rows } = await db.query("SELECT (expires_at = (CURRENT_DATE + 10 + INTERVAL '12 months')::date) AS ok FROM memberships WHERE id = $1", [renewal.id]);
  assert.equal(rows[0].ok, true);
  assert.equal((await call('GET', '/v1/me/e-pass', { token: member.token })).memberId, renewal.id);
  assert.match(await call('GET', '/v1/admin/export/members', { token: admin.token }), /"Hors ligne"/);
});

test('membership: a refusal gives its reason and the person can apply again', async () => {
  const admin = await person('Bureaudeux', { role: 'admin' });
  const member = await person('Refus');
  const body = { plan: 'diaspora', djerbaConnection: 'Ajim' };
  const { id } = await call('POST', '/v1/memberships', { token: member.token, status: 201, body });
  await call('POST', `/v1/admin/memberships/${id}/reject`, { token: admin.token, body: {}, status: 400 });
  await call('POST', `/v1/admin/memberships/${id}/reject`, { token: admin.token, body: { reason: 'Dossier incomplet' } });
  assert.equal((await call('GET', '/v1/memberships/current', { token: member.token })).membership.rejectionReason, 'Dossier incomplet');
  const again = await call('POST', '/v1/memberships', { token: member.token, status: 201, body });
  await call('DELETE', `/v1/memberships/${again.id}`, { token: member.token });
});

test('content: an editor writes, an administrator decides, visitors read only what is online', async () => {
  const admin = await person('Chef', { role: 'admin' });
  const editor = await person('Plume', { role: 'editor' });
  const other = await person('Autre', { role: 'editor' });
  const reader = await person('Lectrice');
  const article = { title: 'Une salle à Ajim', category: 'projets', excerpt: 'Vingt ordinateurs installés.', body: 'Le texte.' };
  await call('POST', '/v1/content/news', { token: reader.token, body: article, status: 403 });
  const { id } = await call('POST', '/v1/content/news', { token: editor.token, body: article, status: 201 });
  await call('PUT', `/v1/content/news/${id}`, { token: other.token, body: article, status: 404 });
  await call('POST', `/v1/content/news/${id}/publish`, { token: editor.token, body: {}, status: 403 });
  await call('POST', `/v1/content/news/${id}/submit`, { token: editor.token });
  assert.equal((await call('GET', '/v1/admin/overview', { token: admin.token })).contentToReview, 1);
  await call('POST', `/v1/content/news/${id}/reject`, { token: admin.token, body: { reason: 'Ajoutez la date.' } });
  assert.equal((await call('GET', '/v1/content/news', { token: editor.token }))[0].reviewNote, 'Ajoutez la date.');
  await call('PUT', `/v1/content/news/${id}`, { token: editor.token, body: { ...article, title: 'Une salle à Ajim en mai' } });
  await call('POST', `/v1/content/news/${id}/submit`, { token: editor.token });
  assert.deepEqual(await call('GET', '/v1/news'), []);
  await call('POST', `/v1/content/news/${id}/publish`, { token: admin.token, body: { notify: true } });
  await call('POST', `/v1/content/news/${id}/publish`, { token: admin.token, body: { notify: true } });
  assert.equal((await call('GET', '/v1/news'))[0].title, 'Une salle à Ajim en mai');
  assert.equal((await call('GET', '/v1/notifications', { token: reader.token })).length, 1); // Told once.
  await call('PUT', `/v1/content/news/${id}`, { token: editor.token, body: article, status: 409 });
  await call('DELETE', `/v1/content/news/${id}`, { token: admin.token, status: 409 });
  await call('POST', `/v1/content/news/${id}/unpublish`, { token: admin.token });
  await call('DELETE', `/v1/content/news/${id}`, { token: admin.token });

  const project = await call('POST', '/v1/content/projects', { token: admin.token, status: 201, body: { title: 'Écoles', category: 'Éducation', summary: 'Équiper les écoles.', location: 'Djerba', stage: 'ongoing', progress: 0.36, milestones: [{ title: 'Robanna', done: true }], beneficiaries: ['Robanna'] } });
  await call('POST', `/v1/content/projects/${project.id}/publish`, { token: admin.token, body: {} });
  const [online] = await call('GET', '/v1/projects');
  assert.deepEqual([online.progress, online.milestones, online.targetCents], [0.36, [{ title: 'Robanna', done: true }], null]);

  const png = Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), Buffer.alloc(200, 7)]);
  const media = await call('POST', '/v1/content/media', { token: editor.token, status: 201, body: { data: png.toString('base64') } });
  const image = await app.inject({ method: 'GET', url: media.url });
  assert.equal(image.headers['content-type'], 'image/png');
  assert.deepEqual(image.rawPayload, png);
  await call('POST', '/v1/content/media', { token: editor.token, status: 400, body: { data: Buffer.from('<svg onload=alert(1)>'.repeat(20)).toString('base64') } });
});

test('events: registration opens and closes', async () => {
  const admin = await person('Evenement', { role: 'admin' });
  const at = (days: number) => new Date(Date.now() + days * 86_400_000).toISOString();
  const event = { title: 'Rencontre', summary: 'Une rencontre à Houmt Souk.', location: 'Houmt Souk', startsAt: at(5) };
  await call('POST', '/v1/content/events', { token: admin.token, body: { ...event, endsAt: at(4) }, status: 400 });
  const { id } = await call('POST', '/v1/content/events', { token: admin.token, body: event, status: 201 });
  await call('POST', `/v1/events/${id}/registration`, { token: admin.token, status: 409 });
  await call('POST', `/v1/content/events/${id}/publish`, { token: admin.token, body: {} });
  await call('POST', `/v1/events/${id}/registration`, { token: admin.token });
  const mine = (await call('GET', '/v1/events', { token: admin.token })).find((e: any) => e.id === id);
  assert.deepEqual([mine.isRegistered, mine.registrations], [true, 1]);
  assert.equal((await call('GET', '/v1/events')).find((e: any) => e.id === id).isRegistered, false);
  await call('DELETE', `/v1/events/${id}/registration`, { token: admin.token });
});

test('directory: hidden by default, e-mail shared only after acceptance, report and block', async () => {
  const a = await person('Alpha'); const b = await person('Beta'); const admin = await person('Modo', { role: 'admin' });
  assert.deepEqual(await call('GET', '/v1/directory?q=beta', { token: a.token }), []);
  await call('POST', '/v1/connections', { token: a.token, body: { recipientId: b.id }, status: 404 });
  await call('PUT', '/v1/directory/me', { token: b.token, body: { visible: true, city: 'Lyon', sector: 'Énergie', skills: ['Solaire'] } });
  const found = await call('GET', '/v1/directory?q=solaire', { token: a.token });
  assert.equal(found[0].userId, b.id);
  assert.ok(!JSON.stringify(found).includes('@'));
  await call('POST', '/v1/connections', { token: a.token, body: { recipientId: b.id }, status: 201 });
  await call('POST', '/v1/connections', { token: a.token, body: { recipientId: b.id }, status: 201 });
  const [incoming] = await call('GET', '/v1/connections', { token: b.token });
  assert.deepEqual([incoming.incoming, incoming.email], [true, null]);
  await call('POST', `/v1/connections/${incoming.id}/accept`, { token: a.token, status: 404 }); // Only the recipient answers.
  await call('POST', `/v1/connections/${incoming.id}/accept`, { token: b.token });
  assert.equal((await call('GET', '/v1/connections', { token: a.token }))[0].email, 'beta@adp.test');
  await call('POST', `/v1/directory/${b.id}/report`, { token: a.token, body: { reason: 'Contenu déplacé' }, status: 201 });
  const [report] = await call('GET', '/v1/admin/reports', { token: admin.token });
  await call('POST', `/v1/directory/${b.id}/block`, { token: a.token });
  assert.deepEqual(await call('GET', '/v1/connections', { token: b.token }), []);
  assert.deepEqual(await call('GET', '/v1/directory?q=solaire', { token: a.token }), []);
  assert.equal((await call('GET', '/v1/directory?q=solaire', { token: admin.token })).length, 1);
  await call('POST', `/v1/admin/reports/${report.id}/resolve`, { token: admin.token, body: { hideProfile: true } });
  assert.deepEqual(await call('GET', '/v1/directory?q=solaire', { token: admin.token }), []);
});

test('deleting an account removes the person and ends every session at once', async () => {
  const user = await person('Partir');
  await call('PUT', '/v1/directory/me', { token: user.token, body: { visible: true, skills: [] } });
  await call('POST', '/v1/messages', { token: user.token, status: 201, body: { topic: 'question', name: 'Partir Test', email: 'partir@adp.test', body: 'Bonjour à toute l’équipe' } });
  assert.equal((await call('GET', '/v1/me/export', { token: user.token })).messages.length, 1);
  await call('DELETE', '/v1/me', { token: user.token });
  await call('GET', '/v1/me', { token: user.token, status: 401 });
  await call('POST', '/v1/auth/refresh', { body: { refreshToken: user.refresh }, status: 401 });
  const { rows } = await db.query('SELECT row_to_json(u)::text AS all FROM users u WHERE id = $1', [user.id]);
  assert.ok(!/partir/i.test(rows[0].all));
  await person('Partir'); // The address is free again.
});

test('roles cannot be self-assigned, and CSV cells cannot carry a formula', async () => {
  const admin = await person('Racine', { role: 'admin' });
  await call('PUT', `/v1/admin/members/${admin.id}/role`, { token: admin.token, body: { role: 'member' }, status: 409 });
  const sly = await call('POST', '/v1/auth/register', { status: 201, body: { firstName: '=1+1', lastName: 'X', email: 'sly@adp.test', country: 'France', password: 'mot-de-passe-long', role: 'admin' } });
  assert.equal(sly.user.role, 'member');
  const { id } = await call('POST', '/v1/memberships', { token: sly.accessToken, status: 201, body: { plan: 'individual', djerbaConnection: 'Midoun' } });
  await call('POST', `/v1/admin/memberships/${id}/approve`, { token: admin.token, body: { paidOffline: true } });
  assert.match(await call('GET', '/v1/admin/export/members', { token: admin.token }), /"'=1\+1"/);
});
