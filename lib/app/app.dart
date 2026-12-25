import 'dart:async';
import 'package:adp_mobile/app/router.dart';
import 'package:adp_mobile/core/design/appearance.dart';
import 'package:adp_mobile/core/design/theme.dart';
import 'package:adp_mobile/core/network/api_client.dart';
import 'package:adp_mobile/core/platform/push.dart';
import 'package:adp_mobile/core/storage/secure_session_store.dart';
import 'package:adp_mobile/data/adp_api.dart';
import 'package:adp_mobile/state/app_cubits.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';

class AdpApp extends StatefulWidget {
  const AdpApp({super.key, this.api});

  /// Replaced in tests.
  final AdpApi? api;
  @override
  State<AdpApp> createState() => _AdpAppState();
}

class _AdpAppState extends State<AdpApp> {
  late final AdpApi _api = widget.api ?? AdpApi(ApiClient(SecureSessionStore()));
  late final _session = SessionCubit(_api);
  late final _member = MemberCubit(_api);
  late final _inbox = InboxCubit(_api);
  late final _overview = OverviewCubit(_api);
  late final GoRouter _router = createRouter(_session);
  late final StreamSubscription<Session> _watch;
  late final AppLifecycleListener _lifecycle;
  String? _person;

  @override
  void initState() {
    super.initState();
    _watch = _session.stream.listen(_personChanged);
    // Back from HelloAsso, or the next day: what depends on the server may have changed.
    _lifecycle = AppLifecycleListener(onResume: () {
      if (!_session.state.signedIn) return;
      _member.load();
      _inbox.load();
      if (_session.state.user!.isAdmin) _overview.load();
    });
    _session.restore();
    Push.start(onOpen: _router.push, onReceive: _inbox.load).then((_) => _session.state.signedIn ? Push.sync(_api) : null);
  }

  void _personChanged(Session session) {
    final user = session.user, person = user == null ? null : '${user.id} ${user.role}';
    if (person == _person) return;
    _person = person;
    _overview.clear();
    _member.clear();
    _inbox.clear();
    if (_person == null) return;
    if (user!.isAdmin) _overview.load();
    _member.load();
    _inbox.load();
    Push.sync(_api);
  }

  @override
  void dispose() {
    _watch.cancel();
    _lifecycle.dispose();
    _router.dispose();
    for (final cubit in [_session, _member, _inbox, _overview]) {
      cubit.close();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepositoryProvider.value(
        value: _api,
        child: MultiBlocProvider(
          providers: [
            BlocProvider.value(value: _session), BlocProvider.value(value: _member), BlocProvider<InboxCubit>.value(value: _inbox), BlocProvider<OverviewCubit>.value(value: _overview),
            BlocProvider(lazy: false, create: (_) => ConfigCubit(_api)..load()),
            BlocProvider(create: (_) => ProjectsCubit(_api)..load()), BlocProvider(create: (_) => NewsCubit(_api)..load()),
            BlocProvider(create: (_) => EventsCubit(_api)..load()), BlocProvider(create: (_) => StatsCubit(_api)..load()),
          ],
          child: ValueListenableBuilder(
            valueListenable: Appearance.mode,
            builder: (_, mode, __) => MaterialApp.router(
              title: 'ADP', debugShowCheckedModeBanner: false, theme: adpTheme(Brightness.light), darkTheme: adpTheme(Brightness.dark), themeMode: mode, routerConfig: _router,
              locale: const Locale('fr'), supportedLocales: const [Locale('fr')], localizationsDelegates: GlobalMaterialLocalizations.delegates,
            ),
          ),
        ),
      );
}
