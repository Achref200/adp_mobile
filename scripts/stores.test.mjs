// node --test scripts/stores.test.mjs
import assert from 'node:assert/strict';
import { cpSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import http from 'node:http';
import os from 'node:os';
import path from 'node:path';
import { after, test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { checkFiles, checkServer, googleScheme } from './stores.mjs';

const project = fileURLToPath(new URL('..', import.meta.url)), root = mkdtempSync(path.join(os.tmpdir(), 'adp-stores-'));
after(() => rmSync(root, { recursive: true, force: true }));
for (const file of ['android/app/build.gradle.kts', 'ios/Runner.xcodeproj/project.pbxproj', 'ios/Runner/Info.plist', 'ios/Runner/Runner.entitlements', 'ios/Flutter/Adp.xcconfig']) {
  mkdirSync(path.dirname(path.join(root, file)), { recursive: true });
  cpSync(path.join(project, file), path.join(root, file));
}
mkdirSync(path.join(root, 'config'));
const web = '1234-web.apps.googleusercontent.com', ios = '1234-ios.apps.googleusercontent.com';
const check = (config) => { writeFileSync(path.join(root, 'config/app.json'), JSON.stringify({ ADP_API_URL: 'https://app.djerbaproject.fr', ...config })); return checkFiles(root); };

test('the return address is the iPhone ID written backwards', () => {
  assert.equal(googleScheme(ios), 'com.googleusercontent.apps.1234-ios');
  for (const bad of [undefined, '', 'hello', 'com.googleusercontent.apps.1234-ios']) assert.equal(googleScheme(bad), null);
});

test('the project itself has no mistake, and empty keys are only missing', () => {
  const { wrong, missing } = check({});
  assert.deepEqual(wrong, []);
  assert.ok(missing.some((line) => line.includes('GOOGLE_IOS_CLIENT_ID')));
  assert.deepEqual(check({ GOOGLE_WEB_CLIENT_ID: web, GOOGLE_IOS_CLIENT_ID: ios }).wrong, []);
});

test('swapped, malformed or half-filled keys stop the release', () => {
  assert.match(check({ GOOGLE_WEB_CLIENT_ID: web, GOOGLE_IOS_CLIENT_ID: web }).wrong.join(), /each needs its own/);
  assert.match(check({ GOOGLE_IOS_CLIENT_ID: 'abc' }).wrong.join(), /not a Google client ID/);
  assert.match(check({ FIREBASE_IOS_API_KEY: 'x' }).wrong.join(), /iPhone is only partly/);
  assert.match(check({ ADP_API_URL: 'https://other.example' }).wrong.join(), /different addresses/);
});

test('removing Apple sign-in or the camera text is caught', () => {
  const rights = path.join(root, 'ios/Runner/Runner.entitlements'), plist = path.join(root, 'ios/Runner/Info.plist');
  const before = [readFileSync(rights, 'utf8'), readFileSync(plist, 'utf8')];
  writeFileSync(rights, before[0].replace('com.apple.developer.applesignin', 'x'));
  writeFileSync(plist, before[1].replace('NSCameraUsageDescription', 'x'));
  const wrong = check({}).wrong.join();
  writeFileSync(rights, before[0]);
  writeFileSync(plist, before[1]);
  assert.match(wrong, /Sign in with Apple is missing/);
  assert.match(wrong, /camera/);
});

test('a server with Google but without Apple, or with another web ID, is refused', async () => {
  const server = http.createServer((req, res) => res.setHeader('content-type', 'application/json').end(JSON.stringify(req.url === '/v1/config' ? { googleClientId: ios, apple: false } : [])));
  await new Promise((ready) => server.listen(0, '127.0.0.1', ready));
  const { wrong } = await checkServer(`http://127.0.0.1:${server.address().port}`, { config: { GOOGLE_WEB_CLIENT_ID: web }, id: 'fr.djerbaproject.app' });
  server.close();
  assert.match(wrong.join(), /must be the web one/);
  assert.match(wrong.join(), /without Apple/);
});
