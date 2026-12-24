import { reconcilePending } from '../services/payments.js';

// Optional, for a host that can keep a process running. On Vercel the app itself,
// the HelloAsso notifications and the admin button cover the same need.
const run = () => reconcilePending().then(({ checked }) => checked && console.info(`Checked ${checked} payment(s).`), console.error);
await run();
setInterval(run, 60_000);
