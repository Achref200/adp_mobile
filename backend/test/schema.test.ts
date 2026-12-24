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
