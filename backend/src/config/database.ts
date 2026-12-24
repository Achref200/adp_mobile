import { mkdirSync } from 'node:fs';
import { Pool } from 'pg';
import { env, isProduction } from './env.js';
import { SCHEMA_SQL } from './schema.js';

export interface QueryResult<T = any> { rows: T[]; rowCount: number }
export interface Queryable { query<T = any>(sql: string, params?: any[]): Promise<QueryResult<T>> }
interface Engine extends Queryable {
  kind: 'postgresql' | 'embedded';
  transaction<T>(work: (tx: Queryable) => Promise<T>): Promise<T>;
  close(): Promise<void>;
}

async function createPostgres(url: string): Promise<Engine> {
  // The timeout has to exceed Neon's cold start (2 to 10 s).
  const pool = new Pool({ connectionString: url, connectionTimeoutMillis: 10_000, max: 5 });
  pool.on('error', (error) => console.error('[Database] Idle connection lost.', error.message));
  await pool.query(SCHEMA_SQL);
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
