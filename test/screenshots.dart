// Draws every screen to an image, with invented example data.
//   flutter test test/screenshots.dart --update-goldens
// Images go to build/screens (not committed). Not a test: its name keeps it out of `flutter test`.
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'fake_server.dart';
import 'helpers.dart';

const _screens = {
  'visitor': {'welcome': '/welcome', 'works': '/adp', 'investment': '/adp/investment', 'summit': '/adp/summit', 'volunteering': '/adp/volunteering', 'home': '/home', 'projects': '/projects', 'project': '/projects/p1', 'news': '/news', 'article': '/news/n1', 'events': '/events', 'event': '/events/e1', 'login': '/login', 'register': '/register', 'donate': '/donate', 'paid': '/payment-return?ref=ref1&result=success', 'contact': '/contact?topic=volunteering', 'privacy': '/legal/privacy', 'about': '/legal/about', 'pass-visitor': '/pass', 'profile-visitor': '/profile'},
  'member': {'home-member': '/home', 'pass': '/pass', 'profile': '/profile', 'membership': '/membership', 'donations': '/donations', 'referral': '/referral', 'directory': '/directory', 'my-card': '/directory/me', 'requests': '/directory/requests', 'notifications': '/notifications', 'me': '/me?welcome=1', 'settings': '/settings'},
  'admin': {'studio': '/studio', 'editor-news': '/studio/news/edit', 'editor-project': '/studio/projects/edit', 'editor-event': '/studio/events/edit', 'home-admin': '/home', 'profile-admin': '/profile', 'admin': '/manage', 'admin-memberships': '/admin/memberships', 'admin-people': '/admin/people', 'admin-messages': '/admin/messages', 'admin-reports': '/admin/reports', 'verify': '/verify/payload.signature'},
};

void main() {
  setUpAll(() async {
    await prepare();
    final sdk = Platform.environment['FLUTTER_ROOT'] ?? File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
    final icons = File('$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    await (FontLoader('MaterialIcons')..addFont(icons.readAsBytes().then((bytes) => ByteData.sublistView(bytes)))).load();
  });
  for (final brightness in Brightness.values) {
    for (final MapEntry(key: who, value: screens) in _screens.entries) {
      testWidgets('$who ${brightness.name}', (tester) async {
        phone(tester, size: const Size(390, 844), brightness: brightness);
        final router = await open(tester, FakeServer(role: who == 'admin' ? 'admin' : 'member', config: const {'googleClientId': 'example'}), signedIn: who != 'visitor');
        for (final MapEntry(key: name, value: path) in screens.entries) {
          router.go(path);
          await settle(tester);
          if (name == 'welcome') {
            for (var step = 0; step < 3; step++) {
              await tester.pump(const Duration(seconds: 3));
              await expectLater(find.byType(MaterialApp), matchesGoldenFile('../build/screens/${brightness.name}/welcome-$step.png'));
              if (step < 2) {
                await tester.tap(find.bySemanticsLabel('Continuer'));
                await tester.pump();
                await tester.pump(const Duration(milliseconds: 700));
                await expectLater(find.byType(MaterialApp), matchesGoldenFile('../build/screens/${brightness.name}/welcome-$step-half.png'));
                await tester.pump(const Duration(seconds: 1));
              }
            }
            continue;
          }
          await expectLater(find.byType(MaterialApp), matchesGoldenFile('../build/screens/${brightness.name}/$name.png'));
        }
      });
    }
  }
}
