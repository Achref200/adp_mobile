# Ready for the App Store and Google Play?

Rules read on 24 December 2026. Apple and Google decide at review: nothing here is a guarantee of acceptance.

## A. Blocking: only ADP can do these

| # | What | Why |
|---|---|---|
| 1 | **Apple Developer account in the association's name** (99 USD a year; needs a D-U-N-S number, free). Ask Apple about the nonprofit fee waiver | A donation app published by an individual is likely to be refused |
| 2 | **Google Play account, type Organisation** (25 USD once) | A *personal* account created after 13 Nov 2023 must first run a test with 12 people for 14 days |
| 3 | **Domain** `app.djerbaproject.fr` pointing to the server | Payment return, shared links, privacy page |
| 4 | **Confirm the identifier** `fr.djerbaproject.app` | Permanent after the first upload |
| 5 | **HelloAsso**: verified association and API keys | No payment without them |
| 6 | **Read and approve the legal texts** (`lib/features/profile/legal_page.dart`): legal name and form, registered office, applicable law, tax receipts | They describe the app truthfully but were not written by a lawyer |
| 7 | **Confirm the membership plans**: 30 / 50 / 40 / 100 € and 12 months (`backend/src/services/plans.ts`) | Taken from the earlier version |
| 8 | **Real content**: projects, at least 3 news items, photos ADP owns | Apple refuses placeholder content (2.1) and thin apps (4.2) |
| 9 | **The original logo file** (SVG, AI or PDF) | Icons use a faithful redrawing of a 170 × 219 px image |

## B. Technical, needs an account or a Mac

- [ ] Fill in the keys: [CONFIGURATION.md](CONFIGURATION.md)
- [ ] New production secrets, and removal of the old demo accounts (`list-demo-accounts`)
- [ ] Android upload key, then a **signed** bundle. The release bundle builds (24 December 2026, 61 MB) but with a test key, which Google refuses
- [ ] iPhone build with **Xcode 26** (required since 28 April 2026). Never built so far: no Mac was available.
      `.github/workflows/ios-check.yml` compiles it on a GitHub Mac, unsigned, once pushed. Sending it to Apple still needs the Apple account
- [ ] `npm run stores -- https://app.djerbaproject.fr` says « Ready to build »
- [ ] Try on a real iPhone and a real Android phone: Google, Apple, one payment and its return, a notification, a scanned e-Pass, VoiceOver and TalkBack
- [ ] One full payment in HelloAsso's test environment, then 1 € for real
- [ ] A reviewer account (active membership) and an admin account, with their passwords in the review notes
- [ ] Screenshots with the real content: iPhone 6.9", iPad 13", Android phone

## C. Rules, and how the app answers them

| Rule | Status |
|---|---|
| **Apple 3.2.1(vi), 3.2.2(iv)**: donations inside an app only for nonprofits approved by Apple | Done: on iPhone, HelloAsso opens in Safari, outside the app |
| **Google Play**: donations to a tax-exempt body do not use Play Billing | Done. Check that ADP qualifies as tax-exempt |
| **Membership dues** outside in-app purchase | Neither store names this case. Explain it in the review notes (text below) |
| **Apple 4.8**: an equivalent to Google sign-in | Done: Google appears on iPhone only together with Apple |
| **Apple 5.1.1(v), Google**: delete the account inside the app | Done: Réglages → Supprimer mon compte, immediate. The Apple link is revoked when its keys are set |
| **Google**: a web page about deletion | Done: `/legal/delete-account` |
| **Usable without an account** | Done: projects, news, events and donations are open |
| **Privacy page** in the app and on the web | Done: `/legal/privacy`. Needs approval (A6) |
| **People's content (1.2)**: report, block, moderate, contact | Done: directory cards can be reported and blocked, admins hide them, terms say so |
| **Notifications** asked only after a tap | Done |
| **Android 15/16**: target API 36, 64-bit | Done: target 36, minimum Android 10 |
| **iOS privacy manifest**, encryption declaration, photo and camera permission texts | Done. The camera is never opened, but the photo picker contains its code and Apple then asks for the text |
| **Icons**, without transparency for Apple | Done. iOS still had Flutter's default icon |
| **Accessibility**: labels, 200 % text, dark mode, reduced motion | Checked by automatic tests; to confirm by ear on a phone |

## D. Answers for the store forms

**Data collected** (Apple App Privacy, Google Data safety). All linked to the person, used only to run the app, never for tracking, never sold:
name, e-mail, country, user ID, donations and dues (amount and date, no card), notification token, messages sent to the team,
directory card (optional), photos (only those the team publishes). Encrypted in transit: yes. Deletion possible: yes.

**Shared with**: HelloAsso (payment), Google or Apple (if chosen for sign-in), Firebase (notifications), the host.

**Age**: general public, no objectionable content; people can contact each other after both agree. Not aimed at children.

**Category**: Social Networking (alternative: Lifestyle). Google: Social.

**Review notes, to paste:**

> ADP is the app of Association Djerba Project, a nonprofit supporting projects on the island of Djerba (Tunisia).
> Donations and annual association dues are paid on HelloAsso, a French payment platform for nonprofits, which opens in Safari outside the app.
> They unlock no digital content: dues are for membership of the real-world association, and each request is approved by its board.
> Reading projects, news and events, and donating, need no account. Demo account: … / …

**Short description (80 characters max):** Les projets de l'Association Djerba Project : suivre, soutenir, adhérer.

## E. Not in this version

Summit programme and votes, award voting, an interactive map, newsletters, English and Arabic.
The Summit, volunteering, investment and awards are presented, then go through a contact form that says so. Do not mention the others in the store page.
