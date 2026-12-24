import 'dart:convert';
import 'package:adp_mobile/core/network/api_client.dart';
import 'package:adp_mobile/data/models.dart';
import 'package:flutter/foundation.dart';

typedef Checkout = ({String ref, String url});

/// Every call the app makes to the ADP server, in one place.
class AdpApi {
  AdpApi(this.client);
  final ApiClient client;
  static const _platform = kIsWeb ? 'web' : 'app';
  List<T> _list<T>(dynamic data, T Function(Json) map) => [for (final item in data as List) map(item as Json)];

  // Account
  Future<({User user, bool isNew})> _enter(String path, Json body) async {
    final data = await client.post(path, body) as Json;
    await client.store.saveSession(accessToken: data['accessToken'], refreshToken: data['refreshToken']);
    return (user: User.fromJson(data['user']), isNew: data['isNew'] == true);
  }

  Future<({User user, bool isNew})> login(String email, String password) => _enter('/v1/auth/login', {'email': email.trim(), 'password': password});
  Future<({User user, bool isNew})> register(Json body) => _enter('/v1/auth/register', body);
  Future<({User user, bool isNew})> external(String provider, Json body) => _enter('/v1/auth/$provider', body);
  Future<({User user, bool isNew})> resetPassword(String email, String code, String password) => _enter('/v1/auth/reset-password', {'email': email.trim(), 'code': code, 'password': password});
  Future<void> forgotPassword(String email) => client.post('/v1/auth/forgot-password', {'email': email.trim()});
  Future<void> changePassword(String current, String next) async {
    final data = await client.post('/v1/auth/change-password', {'current': current, 'password': next}) as Json;
    await client.store.saveSession(accessToken: data['accessToken'], refreshToken: data['refreshToken']);
  }

  Future<void> logout({String? deviceToken}) async {
    final token = await client.store.readRefreshToken();
    try {
      await client.post('/v1/auth/logout', {if (token != null) 'refreshToken': token, if (deviceToken != null) 'deviceToken': deviceToken});
    } on ApiException {
      // Leaving must work without a network too.
    }
    await client.store.clear();
  }

  Future<User> me() async => User.fromJson(await client.get('/v1/me'));
  Future<User> updateMe(Json body) async => User.fromJson(await client.patch('/v1/me', body));
  Future<void> deleteMe() async {
    await client.delete('/v1/me');
    await client.store.clear();
  }

  Future<String> exportMe() async => const JsonEncoder.withIndent('  ').convert(await client.get('/v1/me/export'));

  // Public
  Future<dynamic> raw(String path) => client.get(path);
  Future<void> setRegistration(String id, {required bool join}) => join ? client.post('/v1/events/$id/registration') : client.delete('/v1/events/$id/registration');
  Future<Person> referrer(String code) async => personFromJson(await client.get('/v1/referrals/${Uri.encodeComponent(code.trim())}'));
  Future<void> sendMessage(Json body) => client.post('/v1/messages', body);

  // Payments
  Checkout _checkout(dynamic data) => (ref: data['ref'], url: data['checkoutUrl']);
  Future<Checkout> donate({required int amountCents, String? projectId, String? email, bool anonymous = false}) async => _checkout(await client
      .post('/v1/checkout/donations', {'amountCents': amountCents, 'anonymous': anonymous, 'client': _platform, if (projectId != null) 'projectId': projectId, if (email != null && email.isNotEmpty) 'donorEmail': email}));
  Future<String> monthlyForm() async => (await client.get('/v1/checkout/monthly'))['checkoutUrl'];
  Future<Checkout> payMembership(String id) async => _checkout(await client.post('/v1/checkout/memberships', {'membershipId': id, 'client': _platform}));
  Future<PaymentState> payment(String ref) async => PaymentState.fromJson(await client.get('/v1/payments/$ref'));
  Future<List<Donation>> donations() async => _list(await client.get('/v1/donations'), Donation.fromJson);

  // Membership
  Future<Membership?> membership() async {
    final data = (await client.get('/v1/memberships/current'))['membership'];
    return data == null ? null : Membership.fromJson(data);
  }

  Future<Membership> apply(Json body) async => Membership.fromJson(await client.post('/v1/memberships', body));
  Future<void> withdraw(String id) => client.delete('/v1/memberships/$id');
  Future<EPass> pass() async => EPass.fromJson(await client.get('/v1/me/e-pass'));
  Future<Json> verifyPass(String payload) async => await client.get('/v1/e-pass/verify/$payload');

  // Referral
  Future<Referral> referral() async => Referral.fromJson(await client.get('/v1/me/referral'));
  Future<Person> addReferrer(String code) async => personFromJson(await client.post('/v1/me/referrer', {'code': code.trim()}));

  // Directory
  Future<List<DirectoryProfile>> directory(String query) async => _list(await client.get('/v1/directory', query: {if (query.trim().isNotEmpty) 'q': query.trim()}), DirectoryProfile.fromJson);
  Future<DirectoryCard> myCard() async => DirectoryCard.fromJson(await client.get('/v1/directory/me'));
  Future<void> saveCard(Json body) => client.put('/v1/directory/me', body);
  Future<List<Connection>> connections() async => _list(await client.get('/v1/connections'), Connection.fromJson);
  Future<void> connect(String userId) => client.post('/v1/connections', {'recipientId': userId});
  Future<void> answer(String id, {required bool accept}) => client.post('/v1/connections/$id/${accept ? 'accept' : 'decline'}');
  Future<void> report(String userId, String reason) => client.post('/v1/directory/$userId/report', {'reason': reason});
  Future<void> block(String userId) => client.post('/v1/directory/$userId/block');

  // Notifications
  Future<List<Notice>> notices() async => _list(await client.get('/v1/notifications'), Notice.fromJson);
  Future<void> markRead([String? id]) => client.post('/v1/notifications/read', {if (id != null) 'id': id});
  Future<void> registerDevice(String token, String platform, Map<String, bool> preferences) => client.post('/v1/devices', {'token': token, 'platform': platform, 'preferences': preferences});

  // Team
  Future<List<Content>> managed(String type) async => _list(await client.get('/v1/content/$type'), (json) => contentFromJson(type, json));
  Future<String> saveContent(String type, Json body, {String? id}) async => (id == null ? await client.post('/v1/content/$type', body) : await client.put('/v1/content/$type/$id', body))['id'];
  Future<void> contentAction(String type, String id, String action, [Json body = const {}]) => client.post('/v1/content/$type/$id/$action', body);
  Future<void> deleteContent(String type, String id) => client.delete('/v1/content/$type/$id');
  Future<String> uploadPhoto(Uint8List bytes) async => (await client.post('/v1/content/media', {'data': base64Encode(bytes)}))['url'];

  // Administration
  Future<Json> overview() async => await client.get('/v1/admin/overview');
  Future<List<Json>> adminMemberships(String filter) async => _list(await client.get('/v1/admin/memberships', query: {'filter': filter}), (json) => json);
  Future<void> approve(String id, {required bool paidOffline}) => client.post('/v1/admin/memberships/$id/approve', {'paidOffline': paidOffline});
  Future<bool> refuse(String id, String reason) async => (await client.post('/v1/admin/memberships/$id/reject', {'reason': reason}))['refundNeeded'] == true;
  Future<List<Json>> people(String query) async => _list(await client.get('/v1/admin/members', query: {'q': query}), (json) => json);
  Future<void> setRole(String id, String role) => client.put('/v1/admin/members/$id/role', {'role': role});
  Future<void> hideFromDirectory(String id, {required bool blocked}) => client.put('/v1/admin/members/$id/directory', {'blocked': blocked});
  Future<List<Json>> messages() async => _list(await client.get('/v1/admin/messages'), (json) => json);
  Future<void> handleMessage(String id) => client.post('/v1/admin/messages/$id/handled');
  Future<List<Json>> reports() async => _list(await client.get('/v1/admin/reports'), (json) => json);
  Future<void> resolveReport(String id, {required bool hide}) => client.post('/v1/admin/reports/$id/resolve', {'hideProfile': hide});
  Future<Json> checkPayments() async => await client.post('/v1/admin/payments/check');
  Future<String> exportCsv(String kind) async => '${await client.get('/v1/admin/export/$kind')}';
}
