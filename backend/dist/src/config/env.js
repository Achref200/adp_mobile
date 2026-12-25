import 'dotenv/config';
import { randomBytes } from 'node:crypto';
import { z } from 'zod';
/** An empty variable in a dashboard or .env file means "not configured". */
const optional = (schema) => z.preprocess((value) => (typeof value === 'string' && value.trim() === '' ? undefined : value), schema.optional());
const flag = z.preprocess((value) => (typeof value === 'string' ? ['1', 'true', 'yes', 'on'].includes(value.trim().toLowerCase()) : value), z.boolean().default(false));
const list = z.preprocess((value) => (typeof value === 'string' ? value.split(',').map((item) => item.trim()).filter(Boolean) : value), z.array(z.string()).default([]));
export const isProduction = process.env.NODE_ENV === 'production' || process.env.VERCEL_ENV === 'production' || process.env.VERCEL_ENV === 'preview';
const envSchema = z.object({
    PORT: z.coerce.number().int().positive().default(8080),
    DATABASE_URL: optional(z.string().url()),
    /** Dev only: folder of the embedded PostgreSQL. `memory://` keeps nothing on disk. */
    LOCAL_DATABASE_DIR: z.string().default('./.data/pglite'),
    JWT_ACCESS_SECRET: optional(z.string().min(32)),
    EPASS_SIGNING_SECRET: optional(z.string().min(32)),
    /** Allowed browser origins, comma separated. The first one is the public web address. */
    APP_ORIGIN: list,
    /** Public HTTPS address of this API. HelloAsso refuses non-HTTPS return addresses. */
    PUBLIC_API_URL: optional(z.string().url()),
    /** Custom scheme that reopens the mobile app after a payment. */
    APP_SCHEME: z.string().default('adp'),
    HELLOASSO_ENVIRONMENT: z.enum(['sandbox', 'production']).default('sandbox'),
    HELLOASSO_CLIENT_ID: optional(z.string()),
    HELLOASSO_CLIENT_SECRET: optional(z.string()),
    HELLOASSO_ORGANIZATION_SLUG: optional(z.string()),
    /** Optional: HelloAsso documents signed notifications for partner accounts only. */
    HELLOASSO_WEBHOOK_SECRET: optional(z.string()),
    /** Hosted form used for monthly donations. */
    HELLOASSO_DONATION_FORM_URL: optional(z.string().url()),
    /** Every OAuth client ID whose tokens we accept (web, Android, iOS), comma separated. */
    GOOGLE_CLIENT_IDS: list,
    GOOGLE_CLIENT_ID: optional(z.string()),
    /** iOS bundle ID (and Services ID for the web), comma separated. */
    APPLE_CLIENT_IDS: list,
    APPLE_TEAM_ID: optional(z.string()),
    APPLE_KEY_ID: optional(z.string()),
    APPLE_PRIVATE_KEY: optional(z.string()),
    /** Bundle ID and application ID, the same on both stores. */
    APP_ID: z.string().default('fr.djerbaproject.app'),
    /** SHA-256 fingerprints of the Android signing keys (Google Play's and the upload key), comma separated. */
    ANDROID_CERT_SHA256: list,
    /** Accounts promoted to admin at Google or Apple sign-in (the e-mail is verified there). */
    ADMIN_EMAILS: list,
    FIRST_ADMIN_CODE: optional(z.string().trim().toUpperCase().length(6)),
    SMTP_HOST: optional(z.string()),
    SMTP_PORT: z.coerce.number().int().default(587),
    SMTP_USER: optional(z.string()),
    SMTP_PASS: optional(z.string()),
    SMTP_FROM: optional(z.string()),
    /** Firebase service account JSON, on one line. */
    FIREBASE_SERVICE_ACCOUNT: optional(z.string()),
    CONTACT_EMAIL: optional(z.string().email()),
    CONTACT_PHONE: optional(z.string()),
    MEMBERSHIP_MONTHS: z.coerce.number().int().min(1).max(36).default(12),
    /** Dev only: fill an empty database with example accounts and content. */
    SEED_EXAMPLES: flag,
});
const parsed = envSchema.parse(process.env);
function secret(name) {
    const value = parsed[name];
    if (value)
        return value;
    if (isProduction)
        throw new Error(`[Env] ${name} is required in production (at least 32 characters).`);
    console.warn(`[Env] ${name} is not set: using a random one until the next restart.`);
    return randomBytes(32).toString('hex');
}
if (isProduction && !parsed.DATABASE_URL)
    throw new Error('[Env] DATABASE_URL is required in production.');
/** Until the association sets its own domain, the address Vercel gives the live site. */
const vercelOrigin = process.env.VERCEL_ENV === 'production' && process.env.VERCEL_PROJECT_PRODUCTION_URL ? `https://${process.env.VERCEL_PROJECT_PRODUCTION_URL}` : undefined;
export const env = {
    ...parsed,
    APP_ORIGIN: parsed.APP_ORIGIN.length || !vercelOrigin ? parsed.APP_ORIGIN : [vercelOrigin],
    PUBLIC_API_URL: parsed.PUBLIC_API_URL ?? vercelOrigin,
    JWT_ACCESS_SECRET: secret('JWT_ACCESS_SECRET'),
    EPASS_SIGNING_SECRET: secret('EPASS_SIGNING_SECRET'),
    GOOGLE_CLIENT_IDS: [...new Set([...parsed.GOOGLE_CLIENT_IDS, ...(parsed.GOOGLE_CLIENT_ID ? [parsed.GOOGLE_CLIENT_ID] : [])])],
    ADMIN_EMAILS: parsed.ADMIN_EMAILS.map((email) => email.toLowerCase()),
};
export const features = {
    payments: Boolean(env.HELLOASSO_CLIENT_ID && env.HELLOASSO_CLIENT_SECRET && env.HELLOASSO_ORGANIZATION_SLUG),
    google: env.GOOGLE_CLIENT_IDS.length > 0,
    apple: env.APPLE_CLIENT_IDS.length > 0,
    email: Boolean(env.SMTP_HOST && env.SMTP_FROM),
    push: Boolean(env.FIREBASE_SERVICE_ACCOUNT),
};
