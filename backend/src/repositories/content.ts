import { randomUUID } from 'node:crypto';
import { z } from 'zod';
import { db } from '../config/database.js';
import { notify, notifyEveryone, push, type Notice } from '../services/notifier.js';
import { AppError, type Role } from '../types/api.js';

/**
 * Articles, projects and events share one workflow:
 * draft → pending (sent by an editor) → published, or rejected with a reason.
 */
export type ContentType = 'news' | 'projects' | 'events';
export type ContentStatus = 'draft' | 'pending' | 'published' | 'rejected';

const cover = z.string().max(500).regex(/^(https:\/\/|\/v1\/media\/)/).nullish();
const text = (max: number) => z.string().trim().max(max).nullish();
const title = z.string().trim().min(3).max(200);
export const newsCategories = ['projets', 'evenements', 'recompenses', 'association'] as const;

export const contentSchemas = {
  news: z.object({
    title, category: z.enum(newsCategories), excerpt: z.string().trim().min(10).max(400), body: text(20000), coverImageUrl: cover, projectId: z.string().uuid().nullish(),
  }),
  projects: z.object({
    title, category: z.string().trim().min(2).max(60), summary: z.string().trim().min(10).max(400), body: text(20000), location: z.string().trim().min(2).max(200), coverImageUrl: cover,
    stage: z.enum(['upcoming', 'ongoing', 'completed']), progress: z.number().min(0).max(1), targetCents: z.number().int().positive().max(2_000_000_000).nullish(),
    milestones: z.array(z.object({ title: z.string().trim().min(2).max(160), done: z.boolean() })).max(20).default([]),
    beneficiaries: z.array(z.string().trim().min(2).max(120)).max(60).default([]), featured: z.boolean().default(false),
  }),
  events: z.object({
    title, summary: z.string().trim().min(10).max(400), body: text(20000), location: z.string().trim().min(2).max(200), coverImageUrl: cover,
    startsAt: z.string().datetime({ offset: true }), endsAt: z.string().datetime({ offset: true }).nullish(), registrationOpen: z.boolean().default(true),
  }).refine((event) => !event.endsAt || new Date(event.endsAt) >= new Date(event.startsAt), { message: 'La fin doit suivre le début.', path: ['endsAt'] }),
};

/** API field → column. */
const columns: Record<ContentType, Record<string, string>> = {
  news: { title: 'title', category: 'category', excerpt: 'excerpt', body: 'body', coverImageUrl: 'cover_image_url', projectId: 'project_id' },
  projects: {
    title: 'title', category: 'category', summary: 'summary', body: 'body', location: 'location', coverImageUrl: 'cover_image_url', stage: 'stage', progress: 'progress',
    targetCents: 'target_cents', milestones: 'milestones', beneficiaries: 'beneficiaries', featured: 'featured',
  },
  events: {
    title: 'title', summary: 'summary', body: 'body', location: 'location', coverImageUrl: 'cover_image_url', startsAt: 'starts_at', endsAt: 'ends_at', registrationOpen: 'registration_open',
  },
};

const computed: Record<ContentType, string> = {
  news: '(SELECT title FROM projects p WHERE p.id = t.project_id) AS "projectTitle"',
  projects: `t.raised_cents AS "raisedCents", (SELECT COUNT(*)::int FROM donations d WHERE d.project_id = t.id AND d.status = 'confirmed') AS "donors"`,
  events: '(SELECT COUNT(*)::int FROM event_registrations r WHERE r.event_id = t.id) AS "registrations"',
};
const order: Record<ContentType, string> = {
  news: 't.published_at DESC NULLS LAST', projects: 't.featured DESC, t.published_at DESC NULLS LAST', events: 't.starts_at ASC NULLS LAST',
};
const select = (type: ContentType) =>
  `t.id, ${Object.entries(columns[type]).map(([field, column]) => `t.${column}${column === 'progress' ? '::float8' : ''} AS "${field}"`).join(', ')}, t.published_at AS "publishedAt", ${computed[type]}`;

export async function published(type: ContentType, userId: string | null): Promise<unknown[]> {
  const mine = type === 'events' ? ', EXISTS (SELECT 1 FROM event_registrations r WHERE r.event_id = t.id AND r.user_id = $1::uuid) AS "isRegistered"' : ', $1::uuid IS NULL AS "_"';
  const { rows } = await db.query(`SELECT ${select(type)}${mine} FROM ${type} t WHERE t.status = 'published' ORDER BY ${order[type]} LIMIT 200`, [userId]);
  return rows.map(({ _, ...row }: any) => row);
}

/** Editors see their own work, administrators see everything. */
export async function managed(type: ContentType, userId: string, role: Role): Promise<unknown[]> {
  const { rows } = await db.query(
    `SELECT ${select(type)}, t.status, t.review_note AS "reviewNote", t.updated_at AS "updatedAt", t.author_id AS "authorId", TRIM(u.first_name || ' ' || u.last_name) AS "authorName"
     FROM ${type} t LEFT JOIN users u ON u.id = t.author_id WHERE $1 OR t.author_id = $2
     ORDER BY CASE t.status WHEN 'pending' THEN 0 WHEN 'rejected' THEN 1 WHEN 'draft' THEN 2 ELSE 3 END, t.updated_at DESC LIMIT 300`, [role === 'admin', userId]);
  return rows;
}

type Meta = { status: ContentStatus; authorId: string | null; title: string; publishedAt: Date | null };
async function editable(type: ContentType, id: string, userId: string, role: Role): Promise<Meta> {
  const { rows } = await db.query<Meta>(`SELECT status, author_id AS "authorId", title, published_at AS "publishedAt" FROM ${type} WHERE id = $1`, [id]);
  const row = rows[0];
  if (!row || (role !== 'admin' && row.authorId !== userId)) throw new AppError(404, 'content_not_found', "Ce contenu n'existe pas ou plus.");
  if (role !== 'admin' && row.status === 'published') throw new AppError(409, 'content_locked', 'Ce contenu est en ligne : seul un administrateur peut le modifier.');
  return row;
}

const encode = (field: string, value: unknown) => (value === undefined ? null : field === 'milestones' ? JSON.stringify(value) : value);

export async function save(type: ContentType, input: unknown, author: { userId: string; role: Role }, id?: string): Promise<{ id: string }> {
  const data = contentSchemas[type].parse(input) as Record<string, unknown>;
  const fields = Object.keys(columns[type]);
  const values = fields.map((field) => encode(field, data[field]));
  if (id) {
    await editable(type, id, author.userId, author.role);
    await db.query(
      `UPDATE ${type} SET ${fields.map((field, index) => `${columns[type][field]} = $${index + 2}`).join(', ')}, updated_at = NOW(),
       status = CASE WHEN status = 'rejected' THEN 'draft' ELSE status END WHERE id = $1`, [id, ...values]);
    return { id };
  }
  const created = randomUUID();
  await db.query(
    `INSERT INTO ${type} (id, author_id, status, published, ${fields.map((field) => columns[type][field]).join(', ')}) VALUES ($1,$2,'draft',FALSE,${fields.map((_, index) => `$${index + 3}`).join(',')})`,
    [created, author.userId, ...values]);
  return { id: created };
}

const label: Record<ContentType, string> = { news: 'article', projects: 'projet', events: 'événement' };
const announce: Record<ContentType, { kind: Notice['kind']; body: string }> = {
  news: { kind: 'news', body: 'Une nouvelle actualité est en ligne.' },
  projects: { kind: 'news', body: "Découvrez un nouveau projet de l'association." },
  events: { kind: 'events', body: 'Un nouvel événement est annoncé.' },
};

export async function submit(type: ContentType, id: string, userId: string, role: Role): Promise<void> {
  await editable(type, id, userId, role);
  await db.query(`UPDATE ${type} SET status = 'pending', review_note = NULL, updated_at = NOW() WHERE id = $1 AND status IN ('draft','rejected')`, [id]);
}

/** Members are told once, the first time something goes online, and only if the administrator wants it. */
export async function publish(type: ContentType, id: string, adminId: string, tellMembers: boolean): Promise<void> {
  const meta = await editable(type, id, adminId, 'admin');
  const first = !meta.publishedAt;
  const author: Notice = { kind: 'news', title: `Votre ${label[type]} est en ligne`, body: meta.title, link: `/${type}/${id}` };
  const everyone: Notice = { ...announce[type], title: meta.title, link: `/${type}/${id}` };
  const changed = await db.transaction(async (tx) => {
    const { rowCount } = await tx.query(
      `UPDATE ${type} SET status = 'published', published = TRUE, published_at = COALESCE(published_at, NOW()), reviewed_by = $2, review_note = NULL, updated_at = NOW()
       WHERE id = $1 AND status <> 'published' RETURNING id`, [id, adminId]);
    if (!rowCount) return false;
    if (first && tellMembers) await notifyEveryone(tx, everyone);
    else if (meta.authorId && meta.authorId !== adminId) await notify(tx, meta.authorId, author);
    return true;
  });
  if (!changed) return;
  if (first && tellMembers) await push('everyone', everyone);
  else if (meta.authorId && meta.authorId !== adminId) await push(meta.authorId, author);
}

export async function reject(type: ContentType, id: string, adminId: string, note: string): Promise<void> {
  const meta = await editable(type, id, adminId, 'admin');
  await db.query(`UPDATE ${type} SET status = 'rejected', published = FALSE, review_note = $2, reviewed_by = $3, updated_at = NOW() WHERE id = $1`, [id, note, adminId]);
  if (!meta.authorId || meta.authorId === adminId) return;
  const notice: Notice = { kind: 'news', title: `À corriger : ${meta.title}`.slice(0, 240), body: note, link: '/studio' };
  await notify(db, meta.authorId, notice);
  await push(meta.authorId, notice);
}

export async function unpublish(type: ContentType, id: string): Promise<void> {
  await db.query(`UPDATE ${type} SET status = 'draft', published = FALSE, updated_at = NOW() WHERE id = $1`, [id]);
}

export async function remove(type: ContentType, id: string, userId: string, role: Role): Promise<void> {
  const meta = await editable(type, id, userId, role);
  if (meta.status === 'published') throw new AppError(409, 'content_online', "Retirez d'abord ce contenu de l'application.");
  if (type === 'projects') {
    const { rows } = await db.query('SELECT 1 FROM donations WHERE project_id = $1 LIMIT 1', [id]);
    if (rows.length) throw new AppError(409, 'content_has_donations', 'Des dons sont rattachés à ce projet : il doit être conservé.');
  }
  await db.query(`DELETE FROM ${type} WHERE id = $1`, [id]);
}
