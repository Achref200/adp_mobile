import 'package:adp_mobile/core/design/glass.dart';
import 'package:adp_mobile/app/shell.dart';
import 'package:adp_mobile/core/storage/cache.dart';
import 'package:adp_mobile/features/admin/admin_page.dart';
import 'package:adp_mobile/features/admin/admin_lists.dart';
import 'package:adp_mobile/features/admin/admin_memberships.dart';
import 'package:adp_mobile/features/admin/verify_page.dart';
import 'package:adp_mobile/features/auth/login_page.dart';
import 'package:adp_mobile/features/auth/register_page.dart';
import 'package:adp_mobile/features/auth/reset_page.dart';
import 'package:adp_mobile/features/auth/welcome_page.dart';
import 'package:adp_mobile/features/directory/connections_page.dart';
import 'package:adp_mobile/features/directory/directory_page.dart';
import 'package:adp_mobile/features/directory/my_card_page.dart';
import 'package:adp_mobile/features/donations/donate_page.dart';
import 'package:adp_mobile/features/donations/donations_page.dart';
import 'package:adp_mobile/features/donations/payment_return_page.dart';
import 'package:adp_mobile/features/events/events_page.dart';
import 'package:adp_mobile/features/home/home_page.dart';
import 'package:adp_mobile/features/membership/membership_page.dart';
import 'package:adp_mobile/features/membership/pass_page.dart';
import 'package:adp_mobile/features/news/news_page.dart';
import 'package:adp_mobile/features/profile/contact_page.dart';
import 'package:adp_mobile/features/profile/edit_profile_page.dart';
import 'package:adp_mobile/features/profile/legal_page.dart';
import 'package:adp_mobile/features/profile/notifications_page.dart';
import 'package:adp_mobile/features/profile/profile_page.dart';
import 'package:adp_mobile/features/profile/settings_page.dart';
import 'package:adp_mobile/features/projects/projects_page.dart';
import 'package:adp_mobile/features/referral/referral_page.dart';
import 'package:adp_mobile/features/services/services.dart';
import 'package:adp_mobile/features/services/services_page.dart';
import 'package:adp_mobile/features/studio/editor_page.dart';
import 'package:adp_mobile/features/studio/studio_page.dart';
import 'package:adp_mobile/state/app_cubits.dart';
import 'package:adp_mobile/data/models.dart';
import 'package:adp_mobile/core/design/components.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Read once at start-up.
bool welcomeSeen = true;

/// Reading and donating never ask for an account. These do.
const _private = ['/membership', '/donations', '/referral', '/directory', '/notifications', '/settings', '/me', '/studio', '/manage', '/admin', '/verify'];

/// Sends to the sign-in page and brings back here afterwards.
String signInFor(String path) => Uri(path: '/login', queryParameters: {'from': path}).toString();

GoRouter createRouter(SessionCubit session) {
  final refresh = _Refresh(session);
  GoRoute page(String path, Widget Function(GoRouterState state) build) => GoRoute(path: path, builder: (_, state) => build(state));
  StatefulShellBranch tab(String path, Widget child, [List<RouteBase> routes = const []]) => StatefulShellBranch(routes: [GoRoute(path: path, builder: (_, __) => child, routes: routes)]);
  final root = GlobalKey<NavigatorState>();

  return GoRouter(
    navigatorKey: root, initialLocation: '/home', refreshListenable: refresh,
    redirect: (context, state) {
      final path = state.uri.path;
      if (path == '/' || path.isEmpty) return '/home';
      if (!welcomeSeen && path == '/home') return '/welcome';
      if (!session.state.ready) return null;
      final user = session.state.user;
      bool under(String prefix) => path == prefix || path.startsWith('$prefix/');
      if (user == null && _private.any(under)) return signInFor(state.uri.toString());
      if (user != null && (path == '/login' || path == '/register')) return state.uri.queryParameters['from'] ?? '/home';
      if (user != null && (under('/studio') || under('/verify')) && !user.isTeam) return '/home';
      if (user != null && (under('/admin') || under('/manage')) && !user.isAdmin) return '/home';
      if (path == '/admin') return '/manage';
      return null;
    },
    errorBuilder: (context, _) => Scaffold(extendBodyBehindAppBar: true, appBar: const AdpBar(), body: PageList(children: [Blank(title: 'Page introuvable', text: 'Ce lien ne mène à rien, ou plus.', action: 'Aller à l’accueil', onAction: () => context.go('/home'))])),
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (_, __, shell) => AppShell(shell),
        branches: [
          tab('/home', const HomePage()),
          tab('/projects', const ProjectsPage(), [GoRoute(path: ':id', parentNavigatorKey: root, builder: (_, state) => ProjectPage(state.pathParameters['id']!))]),
          tab('/news', const NewsPage(), [GoRoute(path: ':id', parentNavigatorKey: root, builder: (_, state) => ArticlePage(state.pathParameters['id']!))]),
          tab('/pass', const PassPage()),
          tab('/manage', const AdminPage()),
          tab('/profile', const ProfilePage()),
        ],
      ),
      page('/welcome', (_) => const WelcomePage()),
      page('/login', (state) => LoginPage(from: state.uri.queryParameters['from'])),
      page('/register', (state) => RegisterPage(from: state.uri.queryParameters['from'])),
      page('/reset', (state) => ResetPage(email: state.uri.queryParameters['email'])),
      // Invitation link: the code waits on the phone until the account is created.
      GoRoute(path: '/r/:code', redirect: (_, state) async {
        await Cache.write('invite_code', state.pathParameters['code']);
        return session.state.signedIn ? '/referral' : '/register';
      }),
      page('/adp', (_) => const ServicesPage()),
      GoRoute(path: '/adp/:id', redirect: (_, state) { final found = services.where((service) => service.id == state.pathParameters['id']).firstOrNull; return found == null ? '/adp' : found.path; }, builder: (_, state) => ServicePage(service(state.pathParameters['id']!))),
      page('/events', (_) => const EventsPage()),
      page('/events/:id', (state) => EventPage(state.pathParameters['id']!)),
      page('/donate', (state) => DonatePage(projectId: state.uri.queryParameters['project'])),
      page('/payment-return', (state) => PaymentReturnPage(reference: state.uri.queryParameters['ref'], result: state.uri.queryParameters['result'])),
      page('/donations', (_) => const DonationsPage()),
      page('/membership', (_) => const MembershipPage()),
      page('/referral', (_) => const ReferralPage()),
      page('/directory', (_) => const DirectoryPage()),
      page('/directory/me', (_) => const MyCardPage()),
      page('/directory/requests', (_) => const ConnectionsPage()),
      page('/notifications', (_) => const NotificationsPage()),
      page('/me', (state) => EditProfilePage(welcome: state.uri.queryParameters['welcome'] == '1')),
      page('/settings', (_) => const SettingsPage()),
      page('/contact', (state) => ContactPage(topic: state.uri.queryParameters['topic'] ?? 'question', about: state.uri.queryParameters['about'])),
      page('/legal/:document', (state) => LegalPage(state.pathParameters['document']!)),
      page('/studio', (state) => StudioPage(status: state.uri.queryParameters['status'])),
      page('/studio/:type/edit', (state) => EditorPage(type: state.pathParameters['type']!, content: state.extra is Content ? state.extra as Content : null)),
      page('/admin/memberships', (_) => const AdminMembershipsPage()),
      page('/admin/people', (_) => const AdminPeoplePage()),
      page('/admin/messages', (_) => const AdminMessagesPage()),
      page('/admin/reports', (_) => const AdminReportsPage()),
      page('/verify/:payload', (state) => VerifyPage(state.pathParameters['payload']!)),
    ],
  );
}

class _Refresh extends ChangeNotifier {
  _Refresh(SessionCubit session) {
    var signedIn = session.state.signedIn, ready = session.state.ready, role = session.state.user?.role;
    session.stream.listen((state) {
      if (state.signedIn == signedIn && state.ready == ready && state.user?.role == role) return;
      (signedIn, ready, role) = (state.signedIn, state.ready, state.user?.role);
      notifyListeners();
    });
  }
}
