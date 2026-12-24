import 'package:adp_mobile/app/app.dart';
import 'package:adp_mobile/app/router.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'fake_server.dart';

/// The real font: the default test font is much wider and would report false overflows.
Future<void> prepare() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('fr_FR');
  final loader = FontLoader('Readex Pro');
  for (final weight in ['400Regular', '500Medium', '600SemiBold', '700Bold']) {
    loader.addFont(rootBundle.load('assets/fonts/ReadexPro_$weight.ttf'));
  }
  await loader.load();
}

void phone(WidgetTester tester, {Size size = const Size(360, 740), double text = 1, Brightness brightness = Brightness.light}) {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  tester.platformDispatcher
    ..textScaleFactorTestValue = text
    ..platformBrightnessTestValue = brightness;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
}

Future<GoRouter> open(WidgetTester tester, FakeServer server, {bool signedIn = true, String path = '/home', Map<String, Object> saved = const {}, bool fresh = true}) async {
  welcomeSeen = true;
  if (fresh) SharedPreferences.setMockInitialValues(saved);
  FlutterSecureStorage.setMockInitialValues(signedIn ? {'adp_access_token': 'a', 'adp_refresh_token': 'r'} : {});
  await tester.pumpWidget(AdpApp(key: UniqueKey(), api: server.api()));
  await settle(tester);
  final router = GoRouter.of(tester.element(find.byType(Scaffold).first));
  if (path != '/home') {
    router.go(path);
    await settle(tester);
  }
  return router;
}

/// Not pumpAndSettle: progress indicators never settle.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 90));
  }
}
