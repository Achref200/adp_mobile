# Configuration

The code is finished for everything below. Each service switches on when its keys are present, and the
app hides what is not configured: no button ever leads to something that cannot work.
**Admin → Pas encore configuré** lists what is still off.

Two places receive values:

| Where | What goes there |
|---|---|
| **Vercel → Settings → Environment Variables** | everything secret (list in `backend/.env.example`) |
| **`config/app.json`** (copy of `config/app.example.json`, not committed) | public values built into the phone apps |

Never put a HelloAsso, Apple or Firebase *secret* in `config/app.json`: anything in a phone app can be read by anyone.

## 1. Server (required)

| Variable | Value |
|---|---|
| `DATABASE_URL` | the Neon PostgreSQL address |
| `JWT_ACCESS_SECRET`, `EPASS_SIGNING_SECRET` | two different random texts of 32+ characters. **The server refuses to start in production without them.** Changing the second one invalidates every e-Pass |
| `APP_ORIGIN` | `https://app.djerbaproject.fr` (first = public address used in shared links, invitations and the e-Pass) |
| `PUBLIC_API_URL` | `https://app.djerbaproject.fr` |
| `ADMIN_EMAILS` | the president's e-mail. That person becomes administrator at their first Google or Apple sign-in |
| `FIRST_ADMIN_CODE` | only without Google or Apple: the six-character invitation code of the account whose e-mail is in `ADMIN_EMAILS`. It becomes administrator if there is none yet. Remove it afterwards |
| `CONTACT_EMAIL`, `CONTACT_PHONE` | shown in the app; messages are also sent to the e-mail |

To create a random text:

```powershell
node -e "console.log(require('crypto').randomBytes(32).toString('hex'))"
```

The tables are created and upgraded by themselves at start. Commands, run in `backend/` with `DATABASE_URL` set:

- `npm run manage -- admin someone@example.org`: makes an existing account administrator
- `npm run manage -- starter-content`: adds a first set of projects to edit
- `npm run manage -- list-demo-accounts`: finds the old demonstration accounts, whose password was published in the repository. **Run it before launch.**

## 2. HelloAsso

Step-by-step guide for the association: [CONFIG-PAYMENT.md](../CONFIG-PAYMENT.md). In short:

1. The association's HelloAsso account must be verified, otherwise payments are refused.
2. HelloAsso → **Mon compte → Intégrations et API**: copy the client ID and secret.
3. Set `HELLOASSO_CLIENT_ID`, `HELLOASSO_CLIENT_SECRET`, `HELLOASSO_ORGANIZATION_SLUG` (the name in
   `helloasso.com/associations/<slug>`).
4. In the same page, notification URL: `https://app.djerbaproject.fr/v1/helloasso/webhook`.
5. Test first: create an account on helloasso-sandbox.com, use its keys with `HELLOASSO_ENVIRONMENT=sandbox`,
   make one donation and pay one membership. The admin page says « mode test ».
6. Then the real keys with `HELLOASSO_ENVIRONMENT=production`, and one real payment of 1 €.

Optional: `HELLOASSO_DONATION_FORM_URL`, the address of a hosted donation form, switches on monthly donations.

How it works: the server creates the payment and the person pays on HelloAsso. The app shows « confirmé » only after the server has
asked HelloAsso itself; neither the return page nor the notification is trusted alone. If a notification is lost,
**Admin → Vérifier les paiements en attente** catches up.

## 3. Google sign-in

In [Google Cloud → Credentials](https://console.cloud.google.com/apis/credentials), with the association's Google account:

1. **OAuth consent screen**: External, name `ADP`, support e-mail, privacy page
   `https://app.djerbaproject.fr/legal/privacy`. Then **Publish app**, or only test users can sign in.
2. Create three client IDs:
   - **Web application**: JavaScript origin `https://app.djerbaproject.fr` (and `http://localhost:8080` for tests)
   - **Android**: package `fr.djerbaproject.app` with the SHA-1 of the upload key. Create a second one with the SHA-1
     shown in Play Console → App integrity. Nothing to copy into the app
   - **iOS**: bundle `fr.djerbaproject.app`
3. `config/app.json`: the web ID in `GOOGLE_WEB_CLIENT_ID`, the iOS one in `GOOGLE_IOS_CLIENT_ID`.
4. Run `npm run stores`. It prepares the iPhone project from that file and lists any mistake.
5. Server: `GOOGLE_CLIENT_IDS=<web ID>,<iOS ID>`. The web one must come first.

To try it on this computer, step 3 with the web ID is enough: restart `npm start` and open the sign-in page.
Before each release, `npm run stores -- https://app.djerbaproject.fr` also checks the server.

On iPhone the Google button appears only when Sign in with Apple is configured too, because Apple requires both together.

## 4. Sign in with Apple

Needs the Apple Developer account. In **Certificates, Identifiers & Profiles**:

1. Identifier `fr.djerbaproject.app` with *Sign in with Apple*, *Push Notifications* and *Associated Domains*.
2. A key with *Sign in with Apple*: download the `.p8` once.
3. Server: `APPLE_CLIENT_IDS=fr.djerbaproject.app`, `APPLE_TEAM_ID`, `APPLE_KEY_ID`, `APPLE_PRIVATE_KEY` (the content of
   the `.p8`). They also let the server end the link with Apple when an account is deleted, which Apple requires.

## 5. Notifications

1. A Firebase project (free) with an Android app and an iOS app, both `fr.djerbaproject.app`.
2. Copy the public values from Project settings into `config/app.json`.
3. iPhone: upload the APNs key (`.p8`) in Firebase → Cloud Messaging.
4. Server: `FIREBASE_SERVICE_ACCOUNT` = the service account JSON, on one line.

## 6. E-mail

`SMTP_HOST`, `SMTP_PORT`, `SMTP_USER`, `SMTP_PASS`, `SMTP_FROM`, from any mailbox the association already has.
Used for forgotten passwords and membership decisions. Without it, « mot de passe oublié » sends people to the contact form.

## 7. Links that open the app

The server publishes the two proof files by itself:

- iPhone: needs `APPLE_TEAM_ID`
- Android: `ANDROID_CERT_SHA256` = SHA-256 from Play Console → App integrity, plus the upload key's, comma separated

If the address is not `app.djerbaproject.fr`, change it in `android/app/build.gradle.kts` (`appHost`),
`ios/Flutter/Adp.xcconfig` (`ADP_WEB_HOST`) and `config/app.json`.

## 8. Building

Upload key for Google Play, once. **Keep the file and its password in two safe places**:

```powershell
keytool -genkey -v -keystore android\upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Then `android/key.properties` (already ignored by git):

```
storeFile=upload.jks
storePassword=…
keyAlias=upload
keyPassword=…
```

```powershell
flutter build appbundle --release --dart-define-from-file=config/app.json
```

```powershell
flutter build web --release --no-web-resources-cdn
```

iPhone, on a Mac with Xcode 26: `flutter build ipa --release --dart-define-from-file=config/app.json`.
Increase the number after `+` in `pubspec.yaml` (`1.0.0+1`) for every upload.

After changing `backend/src`: `npm run build` in `backend/`, because Vercel serves `backend/dist`.

## 9. Trying it on this computer

```powershell
node scripts/api-local.mjs
```

opens the whole product at <http://localhost:8080> with an embedded database and example data. Accounts, all with the password
`exemple-local`: `admin@exemple.test`, `redaction@exemple.test`, `membre@exemple.test`, `invitee@exemple.test`.
They are never created in production.

## Publishing the website and the API

GitHub does not publish anything: the website is built on a computer and is not in Git. From the project folder:

```
flutter build web --release --dart-define-from-file=config/app.json
npm run build --prefix backend
vercel deploy --prod --skip-domain   # a separate address, to check first (it uses the live database)
vercel promote <that address>        # makes it the live site
```

`vercel rollback` returns to the previous version.
