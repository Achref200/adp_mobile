import assert from 'node:assert/strict';
import { test } from 'node:test';
import { PGlite } from '@electric-sql/pglite';
import './setup.js';

test('the schema is applied once, then left alone', async () => {
  const { ensureSchema } = await import('../src/config/database.js');
  const lite = new PGlite('memory://');
  let statements = 0;
  const client = {
    query: async (sql: string, params?: any[]) => { statements++; return params ? lite.query(sql, params) : { rows: (await lite.exec(sql)).at(-1)?.rows ?? [] }; },
    release: () => undefined,
  };
  const pool = { connect: async () => client } as any;
  assert.equal(await ensureSchema(pool), true);
  statements = 0;
  assert.equal(await ensureSchema(pool), false);
  assert.equal(statements, 2);
  assert.equal((await lite.query('SELECT 1 FROM users')).rows.length, 0);
  await lite.close();
});

test('old example accounts and content are hidden once, and real ones are left alone', async () => {
  const { RETIRE_EXAMPLES_SQL, SCHEMA_SQL } = await import('../src/config/schema.js');
  const lite = new PGlite('memory://');
  await lite.exec(SCHEMA_SQL);
  const demo = '00000000-0000-4000-8000-000000000001', real = '10000000-0000-4000-8000-000000000001';
  const user = "INSERT INTO users (id, email, first_name, last_name, country, password_hash) VALUES ($1, $2, 'x', 'x', 'x', 'x')";
  await lite.query(user, [demo, 'demo@diaspora.tn']);
  await lite.query(user, [real, 'real@example.org']);
  for (const id of [demo, real]) {
    await lite.query("INSERT INTO refresh_tokens (id, user_id, token_hash, expires_at) VALUES (gen_random_uuid(), $1, $2, NOW() + INTERVAL '1 day')", [id, id.padEnd(64, '0')]);
    await lite.query("INSERT INTO news (id, title, category, excerpt, body, status, published) VALUES ($1, 't', 'c', 'e', 'b', 'published', TRUE)", [id]);
  }
  const state = async () => ({
    open: (await lite.query<{ id: string }>('SELECT id FROM users WHERE deleted_at IS NULL ORDER BY id')).rows.map((row) => row.id),
    sessions: (await lite.query<{ id: string }>('SELECT user_id AS id FROM refresh_tokens WHERE revoked_at IS NULL ORDER BY 1')).rows.map((row) => row.id),
    news: (await lite.query<{ id: string }>("SELECT id FROM news WHERE status = 'published' AND published ORDER BY id")).rows.map((row) => row.id),
  });
  await lite.exec(RETIRE_EXAMPLES_SQL);
  assert.deepEqual(await state(), { open: [real], sessions: [real], news: [real] });
  assert.equal((await lite.query('SELECT 1 FROM users')).rows.length, 2);
  await lite.query("UPDATE news SET status = 'published', published = TRUE WHERE id = $1", [demo]);
  await lite.exec(SCHEMA_SQL + RETIRE_EXAMPLES_SQL);
  assert.deepEqual((await state()).news, [demo, real]);
  await lite.close();
});
