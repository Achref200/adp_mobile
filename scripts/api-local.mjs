// The whole product on one local address: the Vercel function, plus build/web when it exists.
//   node scripts/api-local.mjs     → http://localhost:8080
import { readFile } from 'node:fs/promises';
import http from 'node:http';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('..', import.meta.url));
process.env.DATABASE_URL ??= '';
process.env.APP_ORIGIN ??= 'http://localhost:8080';
process.env.SEED_EXAMPLES ??= 'true';
process.env.LOCAL_DATABASE_DIR ??= path.join(root, 'backend', '.data', 'pglite');
// Google also works here once its web ID is in config/app.json (public value).
const local = await readFile(path.join(root, 'config', 'app.json'), 'utf8').then(JSON.parse, () => ({}));
process.env.GOOGLE_CLIENT_IDS ??= local.GOOGLE_WEB_CLIENT_ID ?? '';
const { default: handler } = await import('../api/index.js');
const web = path.join(root, 'build', 'web');
const types = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.mjs': 'text/javascript', '.json': 'application/json', '.wasm': 'application/wasm', '.png': 'image/png', '.svg': 'image/svg+xml', '.otf': 'font/otf', '.ttf': 'font/ttf' };
const port = Number(process.env.PORT ?? 8080);

http.createServer(async (req, res) => {
  const { pathname } = new URL(req.url, 'http://localhost');
  if (pathname.startsWith('/v1/') || pathname === '/health' || pathname.startsWith('/.well-known/')) return handler(req, res);
  let file = path.join(web, path.normalize(decodeURIComponent(pathname)));
  if (!file.startsWith(web) || !path.extname(file)) file = path.join(web, 'index.html');
  try {
    const body = await readFile(file);
    res.writeHead(200, { 'content-type': types[path.extname(file)] ?? 'application/octet-stream', 'cache-control': 'no-store' }).end(body);
  } catch {
    res.writeHead(404).end('Not found. Build the web version first: flutter build web');
  }
}).listen(port, () => console.log(`ADP: http://localhost:${port}`));
