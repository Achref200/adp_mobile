import { createHash } from 'node:crypto';
import { mkdirSync } from 'node:fs';
import { Pool } from 'pg';
import { env, isProduction } from './env.js';
import { RETIRE_EXAMPLES_SQL, SCHEMA_SQL } from './schema.js';

export interface QueryResult<T = any> { rows: T[]; rowCount: number }
export interface Queryable { query<T = any>(sql: string, params?: any[]): Promise<QueryResult<T>> }
interface Engine extends Queryable {
  kind: 'postgresql' | 'embedded';
  transaction<T>(work: (tx: Queryable) => Promise<T>): Promise<T>;
  close(): Promise<void>;
}

/**
 * Applies the schema only when it changed. Several servers start together when a screen opens: running it in
 * each of them made them wait for one another.
 */
export async function ensureSchema(pool: Pick<Pool, 'connect'>): Promise<boolean> {
  const version = createHash('sha256').update(SCHEMA_SQL + RETIRE_EXAMPLES_SQL).digest('hex');
  const client = await pool.connect();
  const upToDate = async () => {
    const { rows: [known] } = await client.query("SELECT to_regclass('public.schema_version') IS NOT NULL AS present");
    return known.present && (await client.query('SELECT 1 FROM public.schema_version WHERE version = $1', [version])).rows.length > 0;
  };
  try {
    if (await upToDate()) return false;
    await client.query('BEGIN');
    await client.query('SELECT pg_advisory_xact_lock(727274)');
    const apply = !(await upToDate()); // Another server may have done it while this one waited.
    if (apply) {
      await client.query(SCHEMA_SQL);
      await client.query(RETIRE_EXAMPLES_SQL);
      await client.query('CREATE TABLE IF NOT EXISTS public.schema_version (version TEXT PRIMARY KEY, applied_at TIMESTAMPTZ NOT NULL DEFAULT NOW())');
      await client.query('INSERT INTO public.schema_version (version) VALUES ($1) ON CONFLICT DO NOTHING', [version]);
    }
    await client.query('COMMIT');
    return apply;
  } catch (error) {
    await client.query('ROLLBACK').catch(() => undefined);
    throw error;
  } finally {
    client.release();
  }
}

/**
 * Names the first administrator before Google or Apple sign-in exists. A password account does not prove who owns the
 * address, so the account's own invitation code must match too. Does nothing once there is an administrator.
 */
export async function nameFirstAdmin(source: Queryable, emails: string[], code: string | undefined): Promise<boolean> {
  if (!code || !emails.length) return false;
  const { rows } = await source.query(
    `UPDATE users SET role = 'admin' WHERE email = ANY($1) AND referral_code = $2 AND deleted_at IS NULL
     AND NOT EXISTS (SELECT 1 FROM users WHERE role = 'admin' AND deleted_at IS NULL) RETURNING id`, [emails, code]);
  return rows.length > 0;
}

async function createPostgres(url: string): Promise<Engine> {
  // The timeout has to exceed Neon's cold start (2 to 10 s).
  const pool = new Pool({ connectionString: url, connectionTimeoutMillis: 10_000, max: 5 });
  pool.on('error', (error) => console.error('[Database] Idle connection lost.', error.message));
  await ensureSchema(pool);
  const wrap = (source: { query: (sql: string, params?: any[]) => Promise<any> }): Queryable => ({
    async query(sql, params) {
      const result = await source.query(sql, params);
      return { rows: result.rows, rowCount: result.rowCount ?? 0 };
    },
  });
  return {
    kind: 'postgresql',
    ...wrap(pool),
    async transaction(work) {
      const client = await pool.connect();
      try {
        await client.query('BEGIN');
        const value = await work(wrap(client));
        await client.query('COMMIT');
        return value;
      } catch (error) {
        await client.query('ROLLBACK').catch(() => undefined);
        throw error;
      } finally {
        client.release();
      }
    },
    close: () => pool.end(),
  };
}

/** Development and tests: a real PostgreSQL compiled to WebAssembly, same schema and SQL as production. */
async function createEmbedded(dir: string): Promise<Engine> {
  const { PGlite } = await import('@electric-sql/pglite');
  if (!dir.startsWith('memory://')) mkdirSync(dir, { recursive: true });
  const lite = new PGlite(dir);
  await lite.exec(SCHEMA_SQL);
  const wrap = (source: { query: (sql: string, params?: any[]) => Promise<any> }): Queryable => ({
    async query(sql, params) {
      const result = await source.query(sql, params);
      return { rows: result.rows, rowCount: result.affectedRows || result.rows.length };
    },
  });
  return {
    kind: 'embedded',
    ...wrap(lite),
    transaction: (work) => lite.transaction((tx) => work(wrap(tx))) as Promise<any>,
    close: () => lite.close(),
  };
}

let engine: Promise<Engine> | undefined;

async function start(): Promise<Engine> {
  let ready: Engine;
  const local = !isProduction && /@?(localhost|127\.0\.0\.1)[:/]/.test(env.DATABASE_URL ?? '');
  if (env.DATABASE_URL) {
    ready = await createPostgres(env.DATABASE_URL).catch((error) => {
      if (!local) throw error;
      console.warn('[Database] No local PostgreSQL is running: using the embedded one.');
      return createEmbedded(env.LOCAL_DATABASE_DIR);
    });
  } else {
    if (isProduction) throw new Error('DATABASE_URL is required in production.');
    ready = await createEmbedded(env.LOCAL_DATABASE_DIR);
  }
  if (await nameFirstAdmin(ready, env.ADMIN_EMAILS, env.FIRST_ADMIN_CODE)) console.log('[Database] The first administrator is named.');
  if (env.SEED_EXAMPLES && !isProduction) {
    const { seedExamples } = await import('./seed.js');
    await seedExamples(ready);
  }
  return ready;
}

function connected(): Promise<Engine> {
  engine ??= start().catch((error) => {
    engine = undefined; // The next request tries again.
    throw error;
  });
  return engine;
}

export const db = {
  async query<T = any>(sql: string, params: any[] = []): Promise<QueryResult<T>> {
    return (await connected()).query<T>(sql, params);
  },
  async transaction<T>(work: (tx: Queryable) => Promise<T>): Promise<T> {
    return (await connected()).transaction(work);
  },
  async close(): Promise<void> {
    if (engine) await (await engine).close();
    engine = undefined;
  },
};

export async function databaseHealth(): Promise<'postgresql' | 'embedded'> {
  const current = await connected();
  await current.query('SELECT 1');
  return current.kind;
}
