// Before building for the stores: prepares the iPhone side of Google sign-in and lists what is wrong or missing.
//   npm run stores                                     checks the files
//   npm run stores -- https://app.djerbaproject.fr     also checks the server that is online
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const googleId = /^(\d+-[a-z0-9]+)\.apps\.googleusercontent\.com$/;
const firebase = { Android: ['FIREBASE_ANDROID_API_KEY', 'FIREBASE_ANDROID_APP_ID'], iPhone: ['FIREBASE_IOS_API_KEY', 'FIREBASE_IOS_APP_ID'] };

/** What the iPhone must declare for Google to come back to the app. */
export const googleScheme = (id) => { const found = googleId.exec(id ?? ''); return found ? `com.googleusercontent.apps.${found[1]}` : null; };

/** Mistakes stop a release; missing things may be a choice. */
export function checkFiles(root) {
  const wrong = [], missing = [];
  const read = (file) => readFileSync(path.join(root, file), 'utf8');
  const need = (ok, text) => { if (!ok) wrong.push(text); };
  const gradle = read('android/app/build.gradle.kts'), project = read('ios/Runner.xcodeproj/project.pbxproj'), plist = read('ios/Runner/Info.plist');
  const rights = read('ios/Runner/Runner.entitlements'), xcconfig = read('ios/Flutter/Adp.xcconfig');

  const id = /applicationId = "([^"]+)"/.exec(gradle)?.[1];
  const appleIds = [...project.matchAll(/PRODUCT_BUNDLE_IDENTIFIER = ([^;]+);/g)].map((found) => found[1]).filter((value) => !value.endsWith('.RunnerTests'));
  need(appleIds.length && appleIds.every((value) => value === id), `Android (${id}) and iPhone (${[...new Set(appleIds)]}) have different identifiers.`);
  need(Number(/targetSdk = (\d+)/.exec(gradle)?.[1]) >= 36, 'Android must target API 36.');
  need(rights.includes('com.apple.developer.applesignin'), 'Sign in with Apple is missing from Runner.entitlements.');
  need((project.match(/CODE_SIGN_ENTITLEMENTS = Runner\/Runner\.entitlements;/g) ?? []).length === appleIds.length, 'An iPhone build configuration does not use Runner.entitlements.');
  need(plist.includes('$(ADP_GOOGLE_URL_SCHEME)'), 'Info.plist no longer declares the return address of Google.');
  need(plist.includes('NSPhotoLibraryUsageDescription'), 'Info.plist does not explain the use of photos.');
  // The photo picker contains camera code: Apple refuses the upload without this text, even if it never opens.
  need(plist.includes('NSCameraUsageDescription'), 'Info.plist has no text about the camera.');
  need(project.includes('PrivacyInfo.xcprivacy in Resources'), 'The privacy manifest is not part of the iPhone app.');

  const host = /ADP_WEB_HOST = (\S+)/.exec(xcconfig)?.[1], androidHost = /"appHost"\] = "([^"]+)"/.exec(gradle)?.[1];
  need(host === androidHost, `Android opens links from ${androidHost}, iPhone from ${host}.`);

  let config = null;
  if (!existsSync(path.join(root, 'config/app.json'))) missing.push('config/app.json: copy config/app.example.json and fill it in.');
  else {
    try { config = JSON.parse(read('config/app.json')); } catch { wrong.push('config/app.json is not valid JSON.'); }
  }
  if (config) {
    const { ADP_API_URL: api = '', GOOGLE_WEB_CLIENT_ID: web, GOOGLE_IOS_CLIENT_ID: ios } = config;
    need(api.startsWith('https://'), 'ADP_API_URL must start with https://.');
    need(!api.startsWith('https://') || new URL(api).host === host, `ADP_API_URL and the links of the app (${host}) use different addresses.`);
    for (const [name, value] of [['GOOGLE_WEB_CLIENT_ID', web], ['GOOGLE_IOS_CLIENT_ID', ios]]) {
      if (!value) missing.push(`${name}: Google sign-in stays hidden ${name.includes('IOS') ? 'on iPhone' : 'in the local version'}.`);
      else need(googleId.test(value), `${name} is not a Google client ID (expected 1234-abcd.apps.googleusercontent.com).`);
    }
    need(!web || web !== ios, 'The web and iPhone Google IDs are the same: each needs its own.');
    const shared = ['FIREBASE_PROJECT_ID', 'FIREBASE_SENDER_ID'];
    for (const [phone, keys] of Object.entries(firebase)) {
      const filled = [...shared, ...keys].filter((key) => config[key]).length;
      if (filled === 0) missing.push(`Firebase for ${phone}: no notifications.`);
      else need(filled === 4, `Firebase for ${phone} is only partly filled in.`);
    }
  }
  if (!existsSync(path.join(root, 'android/key.properties'))) missing.push('android/key.properties: without the upload key, Google Play refuses the file.');
  return { wrong, missing, config, id };
}

/** What Apple and Google, and the phones, will look for online. */
export async function checkServer(origin, { config, id }) {
  const wrong = [], missing = [];
  const get = async (page) => fetch(new URL(page, origin), { signal: AbortSignal.timeout(15000) }).catch(() => null);
  const json = async (page) => { const answer = await get(page); return answer?.ok ? answer.json().catch(() => null) : null; };
  const server = await json('/v1/config');
  if (!server) return { wrong: [`${origin} does not answer as the ADP server.`], missing };
  if (!server.googleClientId) missing.push('Server: GOOGLE_CLIENT_IDS is empty, Google sign-in is hidden everywhere.');
  else {
    if (config?.GOOGLE_WEB_CLIENT_ID && server.googleClientId !== config.GOOGLE_WEB_CLIENT_ID) wrong.push('The first ID of GOOGLE_CLIENT_IDS on the server must be the web one of config/app.json.');
    if (!server.apple) wrong.push('Google is on without Apple: on iPhone the app hides Google, because Apple requires both. Set APPLE_CLIENT_IDS.');
  }
  if (!server.apple) missing.push('Server: APPLE_CLIENT_IDS is empty, Sign in with Apple is hidden.');
  if (!server.payments) missing.push('Server: HelloAsso is not configured.');
  for (const page of ['/legal/privacy', '/legal/delete-account']) if (!(await get(page))?.ok) wrong.push(`${page} does not open: both stores ask for it.`);
  const apple = await json('/.well-known/apple-app-site-association'), android = await json('/.well-known/assetlinks.json');
  if (!apple?.applinks?.details?.length) missing.push('Server: APPLE_TEAM_ID is empty, links do not open the iPhone app and Apple accounts cannot be unlinked.');
  if (!android?.length) missing.push('Server: ANDROID_CERT_SHA256 is empty, links do not open the Android app.');
  else if (android[0].target.package_name !== id) wrong.push(`assetlinks.json is about ${android[0].target.package_name}, not ${id}.`);
  return { wrong, missing };
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const root = fileURLToPath(new URL('..', import.meta.url)), files = checkFiles(root), origin = process.argv[2];
  const scheme = googleScheme(files.config?.GOOGLE_IOS_CLIENT_ID);
  writeFileSync(path.join(root, 'ios/Flutter/AdpKeys.xcconfig'), `// Written by npm run stores, from config/app.json. Do not edit.\n${scheme ? `ADP_GOOGLE_URL_SCHEME = ${scheme}\n` : ''}`);
  const online = origin ? await checkServer(origin, files) : { wrong: [], missing: [] };
  const wrong = [...files.wrong, ...online.wrong], missing = [...files.missing, ...online.missing];
  if (wrong.length) console.log(`To fix:\n${wrong.map((line) => `  ✗ ${line}`).join('\n')}`);
  if (missing.length) console.log(`Not configured yet:\n${missing.map((line) => `  · ${line}`).join('\n')}`);
  console.log(wrong.length ? '\nDo not build for the stores yet.' : missing.length ? '\nNothing wrong. The items above are simply off.' : '\nReady to build.');
  process.exitCode = wrong.length ? 1 : 0;
}
