// Vercel function in front of the Fastify API compiled to backend/dist.
import { buildApp } from '../backend/dist/src/app.js';

let appPromise;
function getApp() {
  appPromise ??= buildApp().catch((error) => {
    appPromise = undefined; // A failed start must not stick to this instance.
    throw error;
  });
  return appPromise;
}

/** vercel.json passes the original path in `__path`; the other parameters are kept. */
function resolveUrl(req) {
  const [pathname, search = ''] = (req.url || '/').split('?');
  const params = new URLSearchParams(search);
  const target = params.get('__path') || pathname;
  params.delete('__path');
  const rest = params.toString();
  return rest ? `${target}?${rest}` : target;
}

/** The exact bytes received: the HelloAsso signature is computed on them. */
async function readBody(req) {
  const chunks = [];
  if (req.readable) for await (const chunk of req) chunks.push(chunk);
  if (chunks.length) return Buffer.concat(chunks);
  if (req.body == null) return undefined;
  return typeof req.body === 'string' || Buffer.isBuffer(req.body) ? req.body : JSON.stringify(req.body);
}

export const config = { api: { bodyParser: false } };

export default async function handler(req, res) {
  try {
    const app = await getApp();
    const payload = ['GET', 'HEAD'].includes(req.method) ? undefined : await readBody(req);
    const headers = { ...req.headers };
    delete headers['content-length'];
    delete headers['transfer-encoding'];
    if (!payload) delete headers['content-type']; // Fastify refuses an empty body announced as JSON.
    const response = await app.inject({ method: req.method || 'GET', url: resolveUrl(req), headers, payload });
    res.statusCode = response.statusCode;
    for (const [key, value] of Object.entries(response.headers)) if (value != null) res.setHeader(key, value);
    res.end(response.rawPayload);
  } catch (error) {
    console.error('API error:', error); // Details stay in the logs.
    res.statusCode = 500;
    res.setHeader('Content-Type', 'application/json; charset=utf-8');
    res.end(JSON.stringify({ error: { code: 'internal_error', message: 'Le service est momentanément indisponible.' } }));
  }
}
