import cors from '@fastify/cors';
import rateLimit from '@fastify/rate-limit';
import Fastify from 'fastify';
import rawBody from 'fastify-raw-body';
import { ZodError } from 'zod';
import { databaseHealth } from './config/database.js';
import { env, isProduction } from './config/env.js';
import { adminRoutes } from './routes/admin-routes.js';
import { authRoutes } from './routes/auth-routes.js';
import { contentRoutes } from './routes/content-routes.js';
import { memberRoutes } from './routes/member-routes.js';
import { paymentRoutes } from './routes/payment-routes.js';
import { AppError } from './types/api.js';
export async function buildApp(options = {}) {
    // A signed e-Pass is longer than the default limit of 100 characters.
    const app = Fastify({ logger: options.logger ?? true, routerOptions: { maxParamLength: 500 } });
    await app.register(cors, { origin: env.APP_ORIGIN.length ? env.APP_ORIGIN : !isProduction, methods: ['GET', 'POST', 'PUT', 'PATCH', 'DELETE'] });
    await app.register(rawBody, { global: false, encoding: 'utf8', runFirst: true });
    await app.register(rateLimit, {
        max: 300, timeWindow: '1 minute',
        // Behind Vercel every request reaches Fastify from the same address; the real one is in this header.
        keyGenerator: (request) => String(request.headers['x-forwarded-for'] ?? request.ip).split(',')[0].trim(),
        errorResponseBuilder: () => new AppError(429, 'too_many_requests', 'Trop de tentatives. Patientez un instant puis réessayez.'),
    });
    app.setErrorHandler((error, request, reply) => {
        if (error instanceof ZodError)
            return reply.status(400).send({ error: { code: 'validation_error', message: 'Vérifiez les informations saisies.', details: error.flatten() } });
        if (error instanceof AppError)
            return reply.status(error.statusCode).send({ error: { code: error.code, message: error.message, details: error.details } });
        if (error.statusCode && error.statusCode < 500)
            return reply.status(error.statusCode).send({ error: { code: 'bad_request', message: 'Requête refusée.' } });
        request.log.error(error);
        return reply.status(500).send({ error: { code: 'internal_error', message: "Un problème est survenu de notre côté. Réessayez dans un instant." } });
    });
    app.setNotFoundHandler((_request, reply) => reply.status(404).send({ error: { code: 'not_found', message: 'Adresse inconnue.' } }));
    app.get('/health', async (_request, reply) => {
        try {
            return { ok: true, database: await databaseHealth() };
        }
        catch {
            return reply.status(503).send({ ok: false, database: 'unavailable' });
        }
    });
    // Proof, for the phones, that this site and the app belong together: web links then open the app.
    const paths = ['/r/*', '/news/*', '/projects/*', '/events/*', '/verify/*', '/payment-return*'];
    app.get('/.well-known/apple-app-site-association', async (_request, reply) => reply.type('application/json').send({
        applinks: { details: env.APPLE_TEAM_ID ? [{ appIDs: [`${env.APPLE_TEAM_ID}.${env.APP_ID}`], components: paths.map((path) => ({ '/': path })) }] : [] },
    }));
    app.get('/.well-known/assetlinks.json', async () => env.ANDROID_CERT_SHA256.length
        ? [{ relation: ['delegate_permission/common.handle_all_urls'], target: { namespace: 'android_app', package_name: env.APP_ID, sha256_cert_fingerprints: env.ANDROID_CERT_SHA256 } }]
        : []);
    await app.register(authRoutes, { prefix: '/v1/auth' });
    await app.register(contentRoutes, { prefix: '/v1' });
    await app.register(memberRoutes, { prefix: '/v1' });
    await app.register(paymentRoutes, { prefix: '/v1' });
    await app.register(adminRoutes, { prefix: '/v1/admin' });
    return app;
}
