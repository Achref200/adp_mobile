# Payments with HelloAsso

What ADP must do to receive donations and membership fees in the app. The code is finished: payments switch on
when three keys are present. Until then the app says that online payment is not open yet, and charges nobody.

Checked against the HelloAsso documentation on 24 December 2026. HelloAsso can rename its menus.

## What you need

| | From whom |
|---|---|
| A HelloAsso account in the association's name, **verified** | the president or treasurer |
| Access to the Vercel project `adp-mobile` | the person who manages the site |

HelloAsso takes no fee from the association: it lives on optional tips that payers can leave.

## 1. Verify the association

HelloAsso must verify every association before it can receive money. Send the documents it asks for here, replacing the end
of the address with ADP's name on HelloAsso:

`https://admin.helloasso.com/<slug>/verification`

The **slug** is the last part of the public page: in `helloasso.com/associations/my-association` it is `my-association`.
Without this step HelloAsso refuses every payment (error 409), and the app says that the account still has to be verified.

## 2. Try it with fake money first

1. Create an organisation on [helloasso-sandbox.com](https://www.helloasso-sandbox.com). This is a separate site: the real account does not exist there.
2. In its back office, open the API section and copy the **client ID** and **client secret**.
3. Add the keys to Vercel (step 4) with `HELLOASSO_ENVIRONMENT` = `sandbox`.
4. Do the tests of step 6, with one of the test cards HelloAsso provides for the sandbox.

⚠️ While the live site is in test mode, donations made there are not real. Do this before announcing the app, and keep it short.

## 3. Get the real keys

In the back office of the **real**, verified account, open the API section and copy the client ID and client secret.
The key must include the **Checkout** permission. HelloAsso gives it to associations by default.

The secret gives access to the association's payments. Never send it by message, and never put it in `config/app.json`,
in the code or on GitHub. If it leaks, replace it on HelloAsso and then in Vercel.

## 4. Add the keys to Vercel

Vercel → project `adp-mobile` → **Settings → Environment Variables**, environment **Production** only.

| Name | Value | Required |
|---|---|---|
| `HELLOASSO_CLIENT_ID` | client ID | yes |
| `HELLOASSO_CLIENT_SECRET` | client secret, marked *Sensitive* | yes |
| `HELLOASSO_ORGANIZATION_SLUG` | the slug of step 1 | yes |
| `HELLOASSO_ENVIRONMENT` | `sandbox` to test, `production` for real money | yes. **If it is missing, the app stays in test mode** |
| `HELLOASSO_DONATION_FORM_URL` | address of a donation form created on HelloAsso | only for monthly donations |
| `HELLOASSO_WEBHOOK_SECRET` | signature key, if HelloAsso gives you one | no. Leave it out otherwise: a wrong value blocks every notification |

The keys and the environment go together: sandbox keys do not work with `production`, nor the other way round.

Then **redeploy**, or nothing changes: Vercel → Deployments → latest → **⋯ → Redeploy**.

With ADP's own domain, also set `APP_ORIGIN` and `PUBLIC_API_URL` to it (for example `https://app.djerbaproject.fr`).
Until then the server uses the Vercel address by itself.

## 5. Tell HelloAsso where to send notifications

In the same back office, enter this notification address:

`https://adp-mobile-chi.vercel.app/v1/helloasso/webhook`

Do it in the sandbox and in the real account. Change it if the domain changes. A notification only tells the server to look:
it then asks HelloAsso itself whether the payment is real, so a forged one does nothing.

## 6. Test

- [ ] **Profil → Administration** no longer lists HelloAsso under what is not configured, and shows test mode while in the sandbox
- [ ] Donation without an account: pay, come back, the app says it is confirmed
- [ ] Donation cancelled on the HelloAsso page: the app says nothing was paid
- [ ] Membership: apply, pay, then approve it in **Administration → Adhésions**. The e-Pass appears
- [ ] The same amounts appear in the HelloAsso back office
- [ ] After switching to `production` and redeploying: one real donation of 1 €

## Good to know

**Tax receipts.** HelloAsso does **not** send a tax receipt for payments made through the app. If ADP is entitled to issue them,
the treasurer must do it another way. The app promises none. Ask an accountant whether ADP qualifies before mentioning a tax reduction.

**Membership prices** are 30, 50, 40 and 100 €, for 12 months. They are in `backend/src/services/plans.ts` and need ADP's confirmation.
The length is `MEMBERSHIP_MONTHS`.

**Cheque, cash or transfer.** An administrator can approve a membership as paid outside the app.

**Refunds** are made in HelloAsso, not in the app. Refusing a paid membership tells the administrator that a refund is due.

**iPhone.** HelloAsso opens in Safari, outside the app, as Apple requires for donations.

## If something is wrong

| What you see | Cause | What to do |
|---|---|---|
| « Le paiement en ligne n'est pas encore activé » | a key is missing, or no redeploy since | step 4 |
| « HelloAsso n'autorise pas encore l'association à encaisser » | account not verified | step 1 |
| « HelloAsso a refusé la connexion de l'association » | wrong keys, or keys of the other environment | step 4 |
| « HelloAsso n'a pas pu ouvrir le paiement » | payment refused by HelloAsso | Vercel → Logs, search `[HelloAsso]` |
| Paid, but still waiting in the app | lost notification | Administration → **Vérifier les paiements en attente** |
| The HelloAsso page has expired | the link lasts 15 minutes | start again from the app: nothing was charged |
