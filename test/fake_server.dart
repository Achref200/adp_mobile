import 'dart:convert';
import 'dart:typed_data';
import 'package:adp_mobile/core/network/api_client.dart';
import 'package:adp_mobile/core/storage/secure_session_store.dart';
import 'package:adp_mobile/data/adp_api.dart';
import 'package:dio/dio.dart';

/// Answers like the ADP server, from memory. Set [offline] to pull the plug.
class FakeServer implements HttpClientAdapter {
  FakeServer({this.role = 'member', this.config = const {}, this.answers = const {}});
  final String role;
  final Map<String, dynamic> config;

  /// Replaces or adds answers: 'GET /v1/…' → JSON, or a (status, JSON) pair.
  final Map<String, Object?> answers;
  bool offline = false;
  final List<String> calls = [];
  final List<dynamic> bodies = [];

  static const longName = 'Marie-Emmanuelle Ben Abdallah-Fontaine';
  static String day(int offset) => DateTime.now().toUtc().add(Duration(days: offset)).toIso8601String();
  static const project = {
    'id': 'p1', 'title': 'Des bibliothèques vivantes dans les écoles de Midoun', 'category': 'Éducation', 'summary': 'Des livres, des étagères et une personne formée dans chaque école.', 'body': 'Premier paragraphe.\n\n## Un sous-titre\n\nSuite.', 'location': 'Midoun',
    'stage': 'ongoing', 'progress': 0.45, 'targetCents': 1250000, 'raisedCents': 480000, 'donors': 12, 'milestones': [{'title': 'Choisir les écoles', 'done': true}, {'title': 'Installer les étagères', 'done': false}], 'beneficiaries': ['École Ibn Khaldoun'], 'coverImageUrl': null,
  };
  late final Map<String, dynamic> user = {'id': 'u1', 'firstName': 'Marie-Emmanuelle', 'lastName': 'Ben Abdallah-Fontaine', 'email': 'marie-emmanuelle.ben-abdallah@exemple.test', 'country': 'France', 'role': role, 'interests': ['education'], 'referralCode': 'ABC234'};
  static Map<String, dynamic> membership(String status) => {
        'id': 'm1', 'plan': 'individuelle', 'status': status, 'amountCents': 3000, 'submittedAt': day(-20), 'paidAt': status == 'submitted' ? null : day(-19), 'reviewedAt': status == 'active' ? day(-15) : null, 'expiresAt': status == 'active' ? day(200).substring(0, 10) : null,
        'rejectionReason': status == 'rejected' ? 'Merci de préciser votre lien avec l’île.' : null,
      };

  late final Map<String, Object?> _public = {
    'GET /v1/projects': [project, {...project, 'id': 'p2', 'title': 'Replanter le littoral', 'stage': 'completed', 'progress': 1}],
    'GET /v1/news': [for (var i = 1; i < 4; i++) {'id': 'n$i', 'title': 'La bibliothèque de l’école Ibn Khaldoun ouvre ses portes $i', 'category': i == 2 ? 'evenements' : 'projets', 'excerpt': 'Soixante élèves ont choisi leur premier livre.', 'body': 'Un texte.\n\nUn autre.', 'coverImageUrl': null, 'publishedAt': day(-i), 'projectId': 'p1', 'projectTitle': 'Des bibliothèques vivantes'}],
    'GET /v1/events': [{'id': 'e1', 'title': 'Rencontre des adhérents de France', 'summary': 'Une soirée pour préparer l’année.', 'location': 'Maison des associations, Paris', 'startsAt': day(20), 'endsAt': null, 'registrationOpen': true, 'isRegistered': false, 'registrations': 18}],
  };
  late final Map<String, Object?> _known = {
    'GET /v1/config': {
      'payments': true, 'monthlyDonations': true, 'googleClientId': null, 'apple': false, 'passwordReset': true, 'contact': {'email': 'contact@exemple.test', 'phone': null}, 'webUrl': 'https://app.exemple.test',
      'plans': [for (final (id, name) in [('individuelle', 'Individuelle'), ('familiale', 'Familiale'), ('diaspora', 'Diaspora'), ('bienfaiteur', 'Bienfaiteur')]) {'id': id, 'name': name, 'description': 'Une année avec l’association, pour toute la maison.', 'amountCents': 3000}],
      ...config,
    },
    'GET /v1/stats': {'members': 128, 'activeProjects': 4, 'countries': 9},
    ..._public,
    'GET /v1/me': user,
    'GET /v1/memberships/current': {'membership': membership('active')},
    'GET /v1/me/e-pass': {'plan': 'individuelle', 'validUntil': day(200).substring(0, 10), 'qrPayload': 'payload.signature'},
    'GET /v1/me/referral': {'code': 'ABC234', 'link': 'https://app.exemple.test/r/ABC234', 'canAddReferrer': true, 'referrer': null, 'people': [{'firstName': 'Anne-Charlotte', 'joinedAt': day(-3), 'isMember': true}, {'firstName': 'Sami', 'joinedAt': day(-1), 'isMember': false}]},
    'GET /v1/referrals/ABC234': {'firstName': 'Leïla', 'lastInitial': 'B'},
    'GET /v1/donations': [{'amountCents': 2500, 'status': 'confirmed', 'createdAt': day(-9), 'projectTitle': project['title'], 'anonymous': false}, {'amountCents': 1000, 'status': 'pending', 'createdAt': day(0), 'projectTitle': null, 'anonymous': true}],
    'GET /v1/directory': [for (final status in [null, 'pending', 'accepted']) {'userId': 'x$status', 'firstName': 'Marie-Emmanuelle', 'lastName': 'Ben Abdallah-Fontaine', 'country': 'Allemagne', 'city': 'Francfort-sur-le-Main', 'sector': 'Architecture et patrimoine bâti', 'skills': ['Architecture', 'Arabe'], 'requestStatus': status}],
    'GET /v1/directory/me': {'visible': true, 'blocked': false, 'city': 'Lyon', 'sector': 'Enseignement', 'skills': ['Arabe']},
    'GET /v1/connections': [for (final (id, status, incoming) in [('c1', 'pending', true), ('c2', 'accepted', false), ('c3', 'pending', false)]) {'id': id, 'status': status, 'incoming': incoming, 'userId': id, 'firstName': 'Marie-Emmanuelle', 'lastName': 'Ben Abdallah', 'country': 'Tunisie', 'email': status == 'accepted' ? 'une.adresse.vraiment.longue@exemple.test' : null}],
    'GET /v1/notifications': [{'id': 'a1', 'type': 'membership', 'title': 'Votre adhésion est validée', 'body': 'Bienvenue !', 'link': '/pass', 'createdAt': day(0), 'readAt': null}],
    'GET /v1/payments/ref1': {'kind': 'donation', 'status': 'confirmed', 'amountCents': 2500, 'projectTitle': 'Des bibliothèques vivantes'},
    for (final type in ['news', 'projects', 'events']) 'GET /v1/content/$type': [for (final (index, status) in ['draft', 'pending', 'published', 'rejected'].indexed) {...((_public['GET /v1/$type'] as List).first as Map).cast<String, dynamic>(), 'id': '$type$index', 'status': status, 'reviewNote': status == 'rejected' ? 'Ajoutez une date.' : null, 'updatedAt': day(-1), 'authorName': longName}],
    'GET /v1/admin/overview': {'membershipsToReview': 3, 'membershipsUnpaid': 2, 'activeMembers': 128, 'accounts': 240, 'contentToReview': 1, 'messages': 4, 'reports': 1, 'donationsCents': 1234500, 'paymentAlerts': 1, 'features': {'payments': true, 'google': false, 'apple': false, 'email': true, 'push': false, 'helloAssoEnvironment': 'sandbox'}},
    'GET /v1/admin/memberships': [{'id': 'm9', 'plan': 'individuelle', 'amountCents': 3000, 'status': 'paymentConfirmed', 'djerbaConnection': 'Famille à Houmt Souk', 'motivation': 'Aider les écoles.', 'submittedAt': day(-2), 'paidAt': day(-2), 'expiresAt': null, 'rejectionReason': null, 'name': longName, 'email': 'une.adresse.vraiment.longue@exemple.test', 'country': 'France', 'referrerName': 'Leïla B'}],
    'GET /v1/admin/members': [{'id': 'u9', 'name': longName, 'email': 'une.adresse.vraiment.longue@exemple.test', 'country': 'France', 'role': 'editor', 'directoryBlocked': false, 'createdAt': day(-90), 'isMember': true, 'invited': 2}],
    'GET /v1/admin/messages': [{'id': 'g1', 'topic': 'investment', 'name': longName, 'email': 'une.adresse.vraiment.longue@exemple.test', 'body': 'Bonjour, je souhaite ouvrir un atelier.', 'handledAt': null, 'createdAt': day(-1)}],
    'GET /v1/admin/reports': [{'id': 'r1', 'reason': 'Fausse identité', 'createdAt': day(-1), 'reportedId': 'u8', 'reportedName': longName, 'reporterName': 'Leïla B', 'directoryBlocked': false}],
    'GET /v1/e-pass/verify/payload.signature': {'holder': longName, 'plan': 'individuelle', 'validUntil': day(200).substring(0, 10), 'valid': true},
  };

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final call = '${options.method} ${options.path}';
    calls.add(call);
    bodies.add(options.data);
    if (offline) throw DioException.connectionError(requestOptions: options, reason: 'offline');
    var answer = answers.containsKey(call) ? answers[call] : _known[call] ?? (options.method == 'GET' ? null : const {'ok': true});
    var status = 200;
    if (answer is (int, Object?)) (status, answer) = answer;
    if (answer == null) (status, answer) = (404, {'error': {'code': 'not_found', 'message': 'Adresse inconnue.'}});
    return ResponseBody.fromString(jsonEncode(answer), status, headers: {Headers.contentTypeHeader: [Headers.jsonContentType]});
  }

  @override
  void close({bool force = false}) {}

  AdpApi api() => AdpApi(ApiClient(SecureSessionStore(), dio: Dio(BaseOptions(baseUrl: 'http://adp.test'))..httpClientAdapter = this));
}
