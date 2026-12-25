# Architecture

```
lib/
  main.dart, app/       start-up, routes and access rules (router.dart), tab bar (shell.dart)
  core/design/          tokens, theme, components, motion, the ADP pattern
  core/network, storage API client with session renewal, secure tokens, offline cache
  core/platform/        Google, push, opening payment pages: everything that differs per phone
  data/                 models.dart, adp_api.dart: every server call in one place
  state/                session, membership, content, inbox (Cubits); LoadCubit for one-page data
  features/<feature>/   one file per screen
backend/src/            Fastify API: routes → services / repositories → PostgreSQL
api/index.js            the same API as a Vercel function
```

- A screen never calls HTTP. It reads a Cubit or `AdpApi`, and shows loading, error, empty and content with `LoadView`.
- Tokens are kept in Keychain / Keystore. The cache holds what was read last, so that news, projects and the e-Pass open offline.
  Signing out clears everything personal.
- Rights are decided by the server from the role stored in the database. Hiding a button in the app is only courtesy.
- Money: only the server talks to HelloAsso and only HelloAsso's own answer confirms a payment.

## Design rules

- Colours, spacing and corners come only from `tokens.dart` (light and dark). One accent: petrol. Lime is for the main action on dark.
- One family, Readex Pro, bundled. It also has Arabic letters, for a later translation.
- The « leaf » corners (two round, two sharp) come from the logo and are kept for covers, the pass and initials.
- No photo → the drawn ADP pattern, never a stock picture.
- Light, dark or automatic: `appearance.dart`, chosen in Réglages and kept on the device. The first opening is always dark.
- Glass (`glass.dart`) is kept for the two bars. The top one is a plain iOS navigation bar; the bottom one folds on the way down and opens on the way up. With high contrast they are opaque.
- The bar has five tabs. An administrator gets « Gérer » (`/manage`, with the number of things waiting) in place of the e-Pass, which moves to the profile. Android's back gesture returns to the home page first.
- First opening (`cosmos.dart`): the same 3,200 lights draw the Earth, Djerba (real coastline, OpenStreetMap) and the logo. Still picture with Reduce Motion.
- What ADP offers is written in `features/services/services.dart`; its works are projects, edited in the app.
- Motion: transform and opacity only, under 400 ms, springs on press; everything becomes a fade with Reduce Motion.
- Text must stay readable at 200 %: `test/screens_test.dart` checks every screen.

## Checks

`flutter analyze`, `flutter test`, and `npm test` in `backend/`. To look at every screen in light and dark:
`flutter test test/screenshots.dart --update-goldens`, then open `build/screens`.
