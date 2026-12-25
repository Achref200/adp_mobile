import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'fake_server.dart';
import 'helpers.dart';

const _public = ['/welcome', '/home', '/adp', '/adp/volunteering', '/adp/investment', '/adp/summit', '/adp/awards', '/projects', '/projects/p1', '/news', '/news/n1', '/events', '/events/e1', '/pass', '/profile', '/login', '/register', '/reset', '/donate', '/donate?project=p1', '/payment-return?ref=ref1&result=success', '/payment-return?ref=ref1&result=cancelled', '/contact?topic=investment', '/legal/privacy', '/legal/terms', '/legal/about', '/legal/delete-account', '/nowhere'];
const _member = ['/home', '/pass', '/profile', '/membership', '/donations', '/referral', '/directory', '/directory/me', '/directory/requests', '/notifications', '/me', '/me?welcome=1', '/settings'];
const _team = ['/studio', '/studio/news/edit', '/studio/projects/edit', '/studio/events/edit', '/manage', '/admin/memberships', '/admin/people', '/admin/messages', '/admin/reports', '/verify/payload.signature', '/profile'];

/// Every screen is laid out from top to bottom: an overflow or an exception fails the test.
Future<void> _walk(WidgetTester tester, FakeServer server, List<String> paths, {bool signedIn = true}) async {
  final router = await open(tester, server, signedIn: signedIn);
  for (final path in paths) {
    router.go(path);
    await settle(tester);
    expect(tester.takeException(), isNull, reason: path);
    expect(find.byType(Scaffold), findsWidgets, reason: path);
    // The vertical list of the page on top.
    final lists = tester.stateList<ScrollableState>(find.descendant(of: find.byType(ListView).hitTestable(), matching: find.byType(Scrollable))).where((state) => state.position.axis == Axis.vertical && state.position.hasContentDimensions).toList();
    if (lists.isEmpty) continue;
    final position = lists.first.position;
    while (position.pixels < position.maxScrollExtent) {
      position.jumpTo((position.pixels + 500).clamp(0, position.maxScrollExtent));
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull, reason: '$path, scrolled');
    }
  }
}

void main() {
  setUpAll(prepare);
  final layouts = <String, void Function(WidgetTester)>{
    'small phone': (tester) => phone(tester),
    'dark, text at 200 %': (tester) => phone(tester, text: 2, brightness: Brightness.dark),
    'tablet': (tester) => phone(tester, size: const Size(1100, 800)),
  };
  for (final MapEntry(key: name, value: apply) in layouts.entries) {
    testWidgets('visitor screens, $name', (tester) async {
      apply(tester);
      await _walk(tester, FakeServer(), _public, signedIn: false);
    });
    testWidgets('member screens, $name', (tester) async {
      apply(tester);
      await _walk(tester, FakeServer(), _member);
    });
    testWidgets('team screens, $name', (tester) async {
      apply(tester);
      await _walk(tester, FakeServer(role: 'admin'), _team);
    });
  }
  testWidgets('membership in every state', (tester) async {
    phone(tester, text: 1.6);
    for (final status in ['submitted', 'paymentConfirmed', 'active', 'rejected', 'expired', null]) {
      await _walk(tester, FakeServer(answers: {'GET /v1/memberships/current': {'membership': status == null ? null : FakeServer.membership(status)}}), ['/membership', '/pass', '/home']);
    }
  });
}
