import 'package:adp_mobile/core/network/api_client.dart';
import 'package:adp_mobile/core/platform/push.dart';
import 'package:adp_mobile/core/storage/cache.dart';
import 'package:adp_mobile/data/adp_api.dart';
import 'package:adp_mobile/data/models.dart';
import 'package:adp_mobile/state/load_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class Session {
  const Session({this.ready = false, this.user});
  final bool ready;
  final User? user;
  bool get signedIn => user != null;
}

class SessionCubit extends Cubit<Session> {
  SessionCubit(this._api) : super(const Session()) {
    _api.client.onSessionEnded = _ended;
  }
  final AdpApi _api;

  /// Opens with the last known person, then checks. Without a network the person stays signed in.
  Future<void> restore() async {
    if (await _api.client.store.readRefreshToken() == null) return emit(const Session(ready: true));
    final cached = await Cache.read('user');
    if (cached != null) emit(Session(ready: true, user: User.fromJson(cached)));
    try {
      await _set(await _api.me());
    } on ApiException {
      if (!state.ready) emit(const Session(ready: true));
    }
  }

  Future<void> _set(User user) async {
    await Cache.write('user', user.toJson());
    emit(Session(ready: true, user: user));
  }

  Future<bool> _enter(Future<({User user, bool isNew})> request) async {
    final result = await request;
    await Cache.write('invite_code', null);
    await _set(result.user);
    return result.isNew;
  }

  Future<void> login(String email, String password) => _enter(_api.login(email, password));
  Future<void> register(Json body) => _enter(_api.register(body));
  Future<void> resetPassword(String email, String code, String password) => _enter(_api.resetPassword(email, code, password));

  /// True when the account has just been created.
  Future<bool> external(String provider, Json body) => _enter(_api.external(provider, body));
  Future<void> update(Json body) async => _set(await _api.updateMe(body));

  Future<void> signOut() async {
    final device = await Push.token();
    await _api.logout(deviceToken: device);
    await _ended();
  }

  Future<void> deleteAccount() async {
    await _api.deleteMe();
    await _ended();
  }

  Future<void> _ended() async {
    await Cache.forgetPerson();
    if (!isClosed) emit(const Session(ready: true));
  }
}

class ConfigCubit extends Cubit<AppConfig> {
  ConfigCubit(this._api) : super(const AppConfig());
  final AdpApi _api;
  Future<void> load() async {
    final cached = await Cache.read('config');
    if (cached != null) {
      try {
        emit(AppConfig.fromJson(cached));
      } catch (_) {
        // Older format.
      }
    }
    try {
      final json = await _api.raw('/v1/config');
      emit(AppConfig.fromJson(json));
      await Cache.write('config', json);
    } on ApiException {
      // The screens keep what they know; anything that needs the network says so itself.
    }
  }
}

class ProjectsCubit extends LoadCubit<List<Project>> {
  ProjectsCubit(AdpApi api) : super(() => api.raw('/v1/projects'), cacheKey: 'projects', parse: (json) => [for (final item in json) Project.fromJson(item)]);
}

class NewsCubit extends LoadCubit<List<Article>> {
  NewsCubit(AdpApi api) : super(() => api.raw('/v1/news'), cacheKey: 'news', parse: (json) => [for (final item in json) Article.fromJson(item)]);
}

class EventsCubit extends LoadCubit<List<AdpEvent>> {
  EventsCubit(AdpApi api) : super(() => api.raw('/v1/events'), cacheKey: 'events', parse: (json) => [for (final item in json) AdpEvent.fromJson(item)]);
}

class StatsCubit extends LoadCubit<Stats> {
  StatsCubit(AdpApi api) : super(() => api.raw('/v1/stats'), cacheKey: 'stats', parse: (json) => Stats.fromJson(json));
}

class InboxCubit extends LoadCubit<List<Notice>> {
  InboxCubit(this._api) : super.direct(_api.notices);
  final AdpApi _api;
  int get unread => state.data?.where((notice) => !notice.read).length ?? 0;
  Future<void> markRead([String? id]) async {
    try {
      await _api.markRead(id);
      await load();
    } on ApiException {
      // Stays unread until next time.
    }
  }

  void clear() => emit(const Loaded());
}

/// What waits for an administrator. Shared by the home page, the bar and the « Gérer » tab.
class OverviewCubit extends LoadCubit<Json> {
  OverviewCubit(AdpApi api) : super.direct(api.overview);
  static int waiting(Json? data) => [for (final key in const ['membershipsToReview', 'contentToReview', 'reports', 'messages']) data?[key] as int? ?? 0].fold(0, (sum, count) => sum + count);
  void clear() => emit(const Loaded());
}

class MemberState {
  const MemberState({this.membership, this.pass, this.known = false, this.error});
  final Membership? membership;
  final EPass? pass;

  /// False until the server or the phone's memory has answered.
  final bool known;
  final ApiException? error;
}

/// The person's membership and pass. The pass is kept on the phone: it must open at the door of an event without a network.
class MemberCubit extends Cubit<MemberState> {
  MemberCubit(this._api) : super(const MemberState());
  final AdpApi _api;

  Future<void> load() async {
    if (!state.known) {
      final membership = await Cache.read('membership'), pass = await Cache.read('pass');
      if (membership != null) emit(MemberState(known: true, membership: Membership.fromJson(membership), pass: pass == null ? null : EPass.fromJson(pass)));
    }
    try {
      final membership = await _api.membership();
      final pass = membership?.active ?? false ? await _api.pass() : null;
      if (isClosed) return;
      emit(MemberState(known: true, membership: membership, pass: pass));
      await Cache.write('membership', membership?.json);
      await Cache.write('pass', pass?.json);
    } on ApiException catch (error) {
      if (!isClosed) emit(MemberState(known: state.known, membership: state.membership, pass: state.pass, error: error));
    }
  }

  void clear() => emit(const MemberState());
}
