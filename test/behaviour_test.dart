import 'package:adp_mobile/core/design/appearance.dart';
import 'package:flutter/gestures.dart';
import 'package:adp_mobile/core/network/api_client.dart';
import 'package:adp_mobile/app/glass_bar.dart';
import 'package:adp_mobile/features/auth/countries.dart';
import 'package:adp_mobile/features/membership/pass_page.dart';
import 'package:adp_mobile/features/news/news_page.dart';
import 'package:adp_mobile/features/events/events_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'fake_server.dart';
import 'helpers.dart';

void main() {
  setUpAll(prepare);

  testWidgets('the e-Pass and the news still open without a network', (tester) async {
    phone(tester);
    final server = FakeServer();
    await open(tester, server);
    server.offline = true;
    final router = await open(tester, server, fresh: false);
    router.go('/pass');
    await settle(tester);
    expect(find.byType(PassCard), findsOneWidget);
    expect(find.textContaining('Hors connexion'), findsOneWidget);
    router.go('/news');
    await settle(tester);
    expect(find.textContaining('Ibn Khaldoun'), findsWidgets);
  });

  testWidgets('a private page asks to sign in, then opens', (tester) async {
    phone(tester);
    final server = FakeServer();
    final router = await open(tester, FakeServer(answers: {'POST /v1/auth/login': {'accessToken': 'a', 'refreshToken': 'r', 'user': server.user}}), signedIn: false, path: '/referral');
    expect(find.text('Connexion'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).at(0), 'marie@exemple.test');
    await tester.enterText(find.byType(TextFormField).at(1), 'une phrase secrète');
    await tester.testTextInput.receiveAction(TextInputAction.done); // the keyboard's own key
    await settle(tester);
    expect(router.state.uri.path, '/referral');
    expect(find.text('ABC234'), findsOneWidget);
  });

  testWidgets('the glass bar changes tab with a tap or by dragging the lens', (tester) async {
    phone(tester);
    final router = await open(tester, FakeServer());
    await tester.tap(find.bySemanticsLabel('Projets').last);
    await settle(tester);
    expect(router.state.uri.path, '/projects');
    await tester.timedDrag(find.byType(GlassBar), const Offset(130, 0), const Duration(milliseconds: 900));
    await settle(tester);
    expect(router.state.uri.path, '/pass');
  });

  testWidgets('the bottom bar folds on the way down and opens on the way up', (tester) async {
    phone(tester);
    await open(tester, FakeServer());
    bool folded() => tester.widget<GlassBar>(find.byType(GlassBar)).folded;
    final list = find.byType(ListView).hitTestable().first;
    await tester.drag(list, const Offset(0, -300));
    await settle(tester);
    expect(folded(), isTrue);
    await tester.drag(list, const Offset(0, 60));
    await settle(tester);
    expect(folded(), isFalse);
  });

  testWidgets('the first opening leads to an account created in two steps', (tester) async {
    phone(tester, size: const Size(400, 1400));
    final server = FakeServer();
    final router = await open(tester, FakeServer(answers: {'POST /v1/auth/register': {'accessToken': 'a', 'refreshToken': 'r', 'user': server.user}}), signedIn: false, path: '/welcome');
    await tester.drag(find.byType(PageView), const Offset(-300, 0), kind: PointerDeviceKind.mouse);
    await settle(tester);
    expect(find.text('Une seule île.'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Continuer'));
    await settle(tester);
    await settle(tester);
    await tester.tap(find.text('Créer mon compte'));
    await settle(tester);
    expect(router.state.uri.path, '/register');
    await tester.tap(find.text('Continuer'));
    await settle(tester);
    expect(find.text('Entrez votre prénom.'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).at(0), 'Nour');
    await tester.enterText(find.byType(TextFormField).at(1), 'Exemple');
    await tester.tap(find.byType(CountryField));
    await settle(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the chosen appearance applies at once, wins over the phone and is remembered', (tester) async {
    phone(tester);
    addTearDown(() => Appearance.mode.value = ThemeMode.system);
    await open(tester, FakeServer(), path: '/settings');
    Brightness shown() => Theme.of(tester.element(find.text('Apparence'))).brightness;
    expect(shown(), Brightness.light);
    await tester.tap(find.text('Sombre'));
    await settle(tester);
    expect(shown(), Brightness.dark);
    Appearance.mode.value = ThemeMode.system;
    await Appearance.load();
    expect(Appearance.mode.value, ThemeMode.dark);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.tap(find.text('Clair'));
    await settle(tester);
    expect(shown(), Brightness.light);
    await tester.tap(find.text('Automatique'));
    await settle(tester);
    expect(shown(), Brightness.dark);
  });

  testWidgets('a service starts the message with what was picked', (tester) async {
    phone(tester, size: const Size(400, 1400));
    await open(tester, FakeServer(), signedIn: false, path: '/adp/investment');
    await tester.tap(find.text('Solaire'));
    await tester.tap(find.text('En parler à l’équipe'));
    await settle(tester);
    expect(find.textContaining('Ce qui m’intéresse : Solaire.'), findsOneWidget);
  });

  testWidgets('an administrator has « Gérer » in the bar, a member has the e-Pass', (tester) async {
    phone(tester);
    var router = await open(tester, FakeServer(role: 'admin'));
    expect(tester.widget<GlassBar>(find.byType(GlassBar)).tabs.map((tab) => tab.$1), ['Accueil', 'Projets', 'Actualités', 'Gérer', 'Profil']);
    await tester.tap(find.descendant(of: find.byType(GlassBar), matching: find.text('Gérer')));
    await settle(tester);
    expect(router.state.uri.path, '/manage');
    expect(find.text('Écrire une actualité'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(router.state.uri.path, '/home', reason: 'back goes to the home page first');
    router = await open(tester, FakeServer());
    expect(tester.widget<GlassBar>(find.byType(GlassBar)).tabs.map((tab) => tab.$1), contains('e-Pass'));
  });

  testWidgets('news and agenda share one tab', (tester) async {
    phone(tester);
    await open(tester, FakeServer(), path: '/news');
    expect(find.byType(EventRow), findsNothing);
    await tester.tap(find.text('Agenda'));
    await settle(tester);
    expect(find.byType(EventRow), findsWidgets);
  });

  testWidgets('an empty list leads somewhere, for a visitor and for the team', (tester) async {
    phone(tester);
    final server = FakeServer(role: 'admin', answers: {'GET /v1/projects': const []});
    await open(tester, server, signedIn: false, path: '/projects');
    await tester.tap(find.text('Découvrir ce que fait ADP'));
    await settle(tester);
    expect(find.text('Nos services'), findsOneWidget);
    await open(tester, server, path: '/projects');
    await tester.tap(find.text('Publier un projet'));
    await settle(tester);
    expect(find.text('Nouveau projet'), findsOneWidget);
  });

  testWidgets('a simple account cannot open the team pages', (tester) async {
    phone(tester);
    final router = await open(tester, FakeServer(), path: '/admin');
    expect(router.state.uri.path, '/home');
    router.go('/studio');
    await settle(tester);
    expect(router.state.uri.path, '/home');
  });

  testWidgets('the writer sends for review, only an administrator publishes', (tester) async {
    phone(tester, size: const Size(400, 3200));
    await open(tester, FakeServer(role: 'editor'), path: '/studio/news/edit');
    expect(find.text('Envoyer à la relecture'), findsOneWidget);
    expect(find.text('Mettre en ligne…'), findsNothing);
    await open(tester, FakeServer(role: 'admin'), path: '/studio/news/edit');
    expect(find.text('Mettre en ligne…'), findsOneWidget);
  });

  testWidgets('an invitation link fills in the code and names the person', (tester) async {
    phone(tester, size: const Size(400, 1600));
    await open(tester, FakeServer(), signedIn: false, path: '/r/ABC234');
    expect(find.text('Rejoindre ADP'), findsOneWidget);
    expect(find.textContaining('Invitation de Leïla B.'), findsOneWidget);
  });

  testWidgets('without HelloAsso keys the app says so instead of showing a payment button', (tester) async {
    phone(tester);
    await open(tester, FakeServer(config: {'payments': false, 'monthlyDonations': false}), signedIn: false, path: '/donate');
    expect(find.text('Les dons ouvrent bientôt'), findsOneWidget);
    expect(find.textContaining('Donner'), findsNothing);
  });

  testWidgets('a payment is confirmed only when the server says so', (tester) async {
    phone(tester);
    await open(tester, FakeServer(answers: {'GET /v1/payments/ref1': {'kind': 'donation', 'status': 'pending', 'amountCents': 2500, 'projectTitle': null}}), signedIn: false, path: '/payment-return?ref=ref1&result=success');
    expect(find.text('Merci !'), findsNothing);
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text('Pas encore confirmé'), findsOneWidget);
  });

  test('a subtitle does not swallow the paragraph below it', () {
    expect(proseBlocks('Un.\n\n## Titre\nDeux.\nTrois.\n\nQuatre.'), [(heading: false, text: 'Un.'), (heading: true, text: 'Titre'), (heading: false, text: 'Deux.\nTrois.'), (heading: false, text: 'Quatre.')]);
  });

  test('requests that fail together renew the session once', () async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({'adp_access_token': 'old', 'adp_refresh_token': 'r'});
    final server = FakeServer(answers: {'GET /v1/me': (401, {'error': {'code': 'unauthorized', 'message': 'Session expirée.'}}), 'POST /v1/auth/refresh': {'accessToken': 'new', 'refreshToken': 'r2'}});
    final client = server.api().client;
    await Future.wait([for (var i = 0; i < 4; i++) client.get('/v1/me').then<void>((_) {}, onError: (Object error) => expect(error, isA<ApiException>()))]);
    expect(server.calls.where((call) => call == 'POST /v1/auth/refresh').length, 1);
  });
}
