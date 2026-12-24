# ADP API

TypeScript, Fastify and PostgreSQL. The only place that holds the HelloAsso, Apple and Firebase secrets.

```
npm install
cp .env.example .env     # leave DATABASE_URL empty: an embedded PostgreSQL is used
npm run dev              # http://localhost:8080/health
npm test                 # embedded database, no external service
npm run check
npm run build            # writes dist/, which Vercel serves through ../api/index.js
```

Local example accounts (password `exemple-local`): `admin@exemple.test`, `redaction@exemple.test`, `membre@exemple.test`, `invitee@exemple.test`. They are never created in production.

- `src/config/schema.ts` is the only database definition. It runs at start-up and can be repeated. The older files in `database/` are no longer read.
- `src/services/payments.ts` is the only place where a payment is confirmed, always from HelloAsso's own answer.
- First administrator: put the address in `ADMIN_EMAILS` and sign in with Google or Apple, or run `npm run manage -- admin <e-mail>`.
- `npm run manage -- starter-content` adds the projects of the brief as drafts to complete.

Setup of every key: `../docs/CONFIGURATION.md`.
