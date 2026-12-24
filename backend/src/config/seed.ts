import { randomUUID } from 'node:crypto';
import bcrypt from 'bcryptjs';
import type { Queryable } from './database.js';

/**
 * Starting content taken from the association's brief (cahier des charges v2.0).
 * No amount and no date is invented: the team completes them in the app.
 */
export const starterProjects = [
  { title: 'Équipement informatique des écoles', category: 'Éducation', stage: 'ongoing', progress: 0.36, featured: true, location: 'Djerba',
    summary: 'Installer 1 100 ordinateurs dans les écoles de l’île. Environ 400 sont déjà en place.',
    body: 'L’association équipe les écoles de Djerba, village par village. Sedouikech, Robanna et Elhzem sont équipées. Les installations se poursuivent à Ajim, Erriadh et Guellala, puis viendront Mellita, Houmt Souk et Midoun.',
    milestones: [{ title: 'Sedouikech, Robanna et Elhzem équipées', done: true }, { title: 'Ajim, Erriadh et Guellala', done: false }, { title: 'Mellita, Houmt Souk et Midoun', done: false }],
    beneficiaries: ['École de Sedouikech', 'École de Robanna', 'École d’Elhzem'] },
  { title: 'Jardin botanique Le Jenen', category: 'Environnement', stage: 'ongoing', progress: 0, featured: true, location: 'Djerba',
    summary: 'Un jardin pour préserver et faire connaître les plantes de l’île.', body: null, milestones: [], beneficiaries: [] },
  { title: 'Académies de maths, robotique et échecs', category: 'Éducation', stage: 'ongoing', progress: 0, featured: false, location: 'Djerba',
    summary: 'Des ateliers pour donner aux élèves le goût des sciences et de la logique.', body: null, milestones: [], beneficiaries: [] },
  { title: 'Traitement des déchets de Guellala', category: 'Environnement', stage: 'upcoming', progress: 0, featured: false, location: 'Guellala',
    summary: 'Trouver une solution durable pour les déchets de Guellala.', body: null, milestones: [], beneficiaries: [] },
  { title: 'Olympiades de mathématiques et de robotique', category: 'Éducation', stage: 'ongoing', progress: 0, featured: false, location: 'Djerba',
    summary: 'Des concours qui donnent aux élèves l’envie d’aller plus loin.', body: null, milestones: [], beneficiaries: [] },
  { title: 'Conférence sur l’intelligence artificielle', category: 'Éducation', stage: 'completed', progress: 1, featured: false, location: 'Djerba',
    summary: 'Une rencontre pour comprendre ce que l’intelligence artificielle change.', body: null, milestones: [], beneficiaries: [] },
  { title: 'Djerba Sans Plastique', category: 'Environnement', stage: 'completed', progress: 1, featured: false, location: 'Djerba',
    summary: 'Une mobilisation contre le plastique sur l’île.', body: null, milestones: [], beneficiaries: [] },
  { title: 'Mobilisation pendant la COVID', category: 'Santé', stage: 'completed', progress: 1, featured: false, location: 'Djerba',
    summary: 'L’action de l’association pendant la pandémie.', body: null, milestones: [], beneficiaries: [] },
  { title: 'Santé : programme Horizon 2026/2027', category: 'Santé', stage: 'upcoming', progress: 0, featured: false, location: 'Djerba',
    summary: 'Les projets de santé en préparation.', body: null, milestones: [], beneficiaries: [] },
  { title: 'Plan énergétique', category: 'Énergie', stage: 'upcoming', progress: 0, featured: false, location: 'Djerba',
    summary: 'Préparer une énergie plus durable pour l’île.', body: null, milestones: [], beneficiaries: [] },
] as const;

export async function insertStarterProjects(source: Queryable, status: 'draft' | 'published'): Promise<number> {
  let added = 0;
  for (const project of starterProjects) {
    const { rowCount } = await source.query(
      `INSERT INTO projects (id, title, category, stage, progress, featured, location, summary, body, milestones, beneficiaries, status, published, published_at)
       SELECT $1,$2::varchar,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12::varchar,$12::varchar = 'published', CASE WHEN $12::varchar = 'published' THEN NOW() END WHERE NOT EXISTS (SELECT 1 FROM projects WHERE title = $2::varchar) RETURNING id`,
      [randomUUID(), project.title, project.category, project.stage, project.progress, project.featured, project.location, project.summary, project.body, JSON.stringify(project.milestones), project.beneficiaries, status]);
    added += rowCount;
  }
  return added;
}

/** Local development only. Never runs in production. */
export async function seedExamples(source: Queryable): Promise<void> {
  const { rows } = await source.query('SELECT 1 FROM users LIMIT 1');
  if (rows.length) return;
  const hash = await bcrypt.hash('exemple-local', 10);
  const user = async (email: string, first: string, last: string, country: string, role: string, code: string, referredBy: string | null = null) => {
    const id = randomUUID();
    await source.query('INSERT INTO users (id, email, first_name, last_name, country, password_hash, role, referral_code, referred_by, referred_at, directory_visible) VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9::uuid, CASE WHEN $9::uuid IS NULL THEN NULL ELSE NOW() END, TRUE)', [id, email, first, last, country, hash, role, code, referredBy]);
    return id;
  };
  const admin = await user('admin@exemple.test', 'Amel', 'Exemple', 'Tunisie', 'admin', 'ADMXYZ');
  const member = await user('membre@exemple.test', 'Sami', 'Exemple', 'France', 'member', 'SAMXYZ');
  const invited = await user('invitee@exemple.test', 'Leïla', 'Exemple', 'Canada', 'member', 'LEYXYZ', member);
  const editor = await user('redaction@exemple.test', 'Nour', 'Exemple', 'Tunisie', 'editor', 'NURXYZ', member);
  await source.query("INSERT INTO memberships (user_id, plan, amount_cents, djerba_connection, status, submitted_at, paid_at, expires_at) VALUES ($1,'diaspora',4000,'Famille à Houmt Souk','active',NOW(),NOW(),CURRENT_DATE + 300), ($2,'individual',3000,'Née à Midoun','paymentConfirmed',NOW(),NOW(),NULL)", [member, invited]);
  for (const [id, city, sector, skills] of [[member, 'Lyon', 'Informatique', ['Développement web', 'Formation']], [invited, 'Montréal', 'Énergie', ['Solaire', 'Gestion de projet']], [editor, 'Tunis', 'Communication', ['Rédaction', 'Photo']]] as const) {
    await source.query('INSERT INTO networking_profiles (user_id, city, sector, skills) VALUES ($1,$2,$3,$4)', [id, city, sector, skills]);
  }
  await insertStarterProjects(source, 'published');
  const { rows: [school] } = await source.query("SELECT id FROM projects WHERE category = 'Éducation' ORDER BY featured DESC LIMIT 1");
  await source.query(
    `INSERT INTO news (title, category, excerpt, body, project_id, author_id, status, published, published_at) VALUES
     ('Exemple : les ordinateurs arrivent à Ajim','projets','Texte d’exemple pour le développement. L’équipe ADP écrira les vrais articles ici.','Ce texte montre la mise en page d’un article.\n\nIl disparaît en production.',$1,$2,'published',TRUE,NOW()),
     ('Exemple : préparer les Excellence Awards','recompenses','Texte d’exemple pour le développement, sans annonce réelle.',NULL,NULL,$2,'published',TRUE,NOW() - INTERVAL '3 days'),
     ('Exemple : article à relire','association','Un article envoyé par la rédaction, en attente de relecture.','Texte à relire.',NULL,$3,'pending',FALSE,NULL)`, [school.id, admin, editor]);
  await source.query("INSERT INTO events (title, summary, location, starts_at, ends_at, author_id, status, published, published_at) VALUES ('Exemple : rencontre des membres','Un événement d’exemple pour le développement.','Houmt Souk',NOW() + INTERVAL '20 days',NOW() + INTERVAL '20 days 3 hours',$1,'published',TRUE,NOW())", [admin]);
  await source.query("INSERT INTO notifications (user_id, type, title, body, link) VALUES ($1,'referral','Leïla vous a rejoint','Votre invitation a fonctionné.','/referral')", [member]);
  await source.query("INSERT INTO messages (user_id, topic, name, email, body) VALUES ($1,'volunteering','Sami Exemple','membre@exemple.test','Je peux aider à installer des ordinateurs cet été.')", [member]);
  console.log('[Database] Example data added for local development.');
}
