typedef Json = Map<String, dynamic>;
DateTime? _date(dynamic value) => value == null ? null : DateTime.parse(value as String);
List<String> _strings(dynamic value) => [for (final item in value as List? ?? const []) '$item'];

class User {
  const User({required this.id, required this.firstName, required this.lastName, required this.email, required this.country, required this.role, required this.interests, required this.referralCode});
  factory User.fromJson(Json j) => User(id: j['id'], firstName: j['firstName'], lastName: j['lastName'], email: j['email'], country: j['country'], role: j['role'] ?? 'member', interests: _strings(j['interests']), referralCode: j['referralCode']);
  final String id, firstName, lastName, email, country, role;
  final List<String> interests;
  final String? referralCode;
  String get name => '$firstName $lastName'.trim();
  bool get isTeam => role != 'member';
  bool get isAdmin => role == 'admin';

  /// Google and Apple do not give the country, and sometimes no name.
  bool get incomplete => country.trim().length < 2 || lastName.trim().isEmpty;
  Json toJson() => {'id': id, 'firstName': firstName, 'lastName': lastName, 'email': email, 'country': country, 'role': role, 'interests': interests, 'referralCode': referralCode};
}

class Plan {
  Plan.fromJson(Json j) : id = j['id'], name = j['name'], description = j['description'], amountCents = j['amountCents'];
  final String id, name, description;
  final int amountCents;
}

/// What the server has switched on. Everything is off until it answers.
class AppConfig {
  const AppConfig({this.payments = false, this.monthlyDonations = false, this.apple = false, this.passwordReset = false, this.plans = const [], this.contactEmail, this.contactPhone, this.webUrl, this.googleClientId});
  factory AppConfig.fromJson(Json j) => AppConfig(
      payments: j['payments'], monthlyDonations: j['monthlyDonations'], apple: j['apple'], passwordReset: j['passwordReset'], plans: [for (final plan in j['plans']) Plan.fromJson(plan)],
      contactEmail: j['contact']['email'], contactPhone: j['contact']['phone'], webUrl: j['webUrl'], googleClientId: j['googleClientId']);
  final bool payments, monthlyDonations, apple, passwordReset;
  final List<Plan> plans;
  final String? contactEmail, contactPhone, webUrl, googleClientId;
  String planName(String id) => plans.where((plan) => plan.id == id).firstOrNull?.name ?? id;
}

class Stats {
  Stats.fromJson(Json j) : members = j['members'], activeProjects = j['activeProjects'], countries = j['countries'];
  final int members, activeProjects, countries;
}

/// Fields shared by what the team publishes, with the review state for the team area.
sealed class Content {
  Content(Json j)
      : json = j, id = j['id'], title = j['title'], body = j['body'], cover = j['coverImageUrl'], publishedAt = _date(j['publishedAt']),
        status = j['status'] ?? 'published', reviewNote = j['reviewNote'], updatedAt = _date(j['updatedAt']), authorName = j['authorName'], authorId = j['authorId'];
  final Json json;
  final String id, title, status;
  final String? body, cover, reviewNote, authorName, authorId;
  final DateTime? publishedAt, updatedAt;
  String get summary;
  String get type;
}

class Article extends Content {
  Article.fromJson(super.j) : category = j['category'] ?? 'association', excerpt = j['excerpt'], projectId = j['projectId'], projectTitle = j['projectTitle'];
  final String category, excerpt;
  final String? projectId, projectTitle;
  @override
  String get summary => excerpt;
  @override
  String get type => 'news';
}

typedef Milestone = ({String title, bool done});

class Project extends Content {
  Project.fromJson(super.j)
      : category = j['category'], summary = j['summary'], location = j['location'], stage = j['stage'], progress = (j['progress'] as num).toDouble(), targetCents = j['targetCents'], raisedCents = j['raisedCents'] ?? 0,
        donors = j['donors'] ?? 0, featured = j['featured'] ?? false, milestones = [for (final m in j['milestones'] ?? const []) (title: m['title'] as String, done: m['done'] as bool)], beneficiaries = _strings(j['beneficiaries']);
  final String category, location, stage;
  @override
  final String summary;
  final double progress;
  final int? targetCents;
  final int raisedCents, donors;
  final bool featured;
  final List<Milestone> milestones;
  final List<String> beneficiaries;
  @override
  String get type => 'projects';
}

class AdpEvent extends Content {
  AdpEvent.fromJson(super.j) : summary = j['summary'] ?? '', location = j['location'] ?? '', startsAt = _date(j['startsAt']) ?? DateTime(2000), endsAt = _date(j['endsAt']), registrationOpen = j['registrationOpen'] ?? false, isRegistered = j['isRegistered'] ?? false, registrations = j['registrations'] ?? 0;
  @override
  final String summary;
  final String location;
  final DateTime startsAt;
  final DateTime? endsAt;
  final bool registrationOpen, isRegistered;
  final int registrations;
  bool get past => (endsAt ?? startsAt).isBefore(DateTime.now());
  @override
  String get type => 'events';
}

Content contentFromJson(String type, Json j) => switch (type) { 'news' => Article.fromJson(j), 'projects' => Project.fromJson(j), _ => AdpEvent.fromJson(j) };

class Membership {
  Membership.fromJson(Json j) : json = j, id = j['id'], plan = j['plan'], status = j['status'], amountCents = j['amountCents'], expiresAt = _date(j['expiresAt']), submittedAt = _date(j['submittedAt']), paidAt = _date(j['paidAt']), reviewedAt = _date(j['reviewedAt']), rejectionReason = j['rejectionReason'];
  final Json json;
  final String id, plan, status;
  final int amountCents;
  final DateTime? expiresAt, submittedAt, paidAt, reviewedAt;
  final String? rejectionReason;
  bool get active => status == 'active';
  bool get inReview => status == 'paymentConfirmed' || status == 'pendingReview';
  bool get renewable => active && expiresAt != null && expiresAt!.difference(DateTime.now()).inDays <= 60;
}

class EPass {
  EPass.fromJson(Json j) : json = j, plan = j['plan'], validUntil = DateTime.parse(j['validUntil']), qrPayload = j['qrPayload'];
  final Json json;
  final String plan, qrPayload;
  final DateTime validUntil;
  bool get expired => DateTime.now().isAfter(validUntil.add(const Duration(days: 1)));
}

class Donation {
  Donation.fromJson(Json j) : amountCents = j['amountCents'], status = j['status'], createdAt = DateTime.parse(j['createdAt']), projectTitle = j['projectTitle'], anonymous = j['anonymous'];
  final int amountCents;
  final String status;
  final DateTime createdAt;
  final String? projectTitle;
  final bool anonymous;
}

typedef Person = ({String firstName, String lastInitial});
Person personFromJson(Json j) => (firstName: j['firstName'] as String, lastInitial: j['lastInitial'] as String? ?? '');

class Referral {
  Referral.fromJson(Json j)
      : code = j['code'], link = j['link'], canAddReferrer = j['canAddReferrer'], referrer = j['referrer'] == null ? null : personFromJson(j['referrer']),
        people = [for (final p in j['people']) (firstName: p['firstName'] as String, joinedAt: DateTime.parse(p['joinedAt']), isMember: p['isMember'] as bool)];
  final String code;
  final String? link;
  final bool canAddReferrer;
  final Person? referrer;
  final List<({String firstName, DateTime joinedAt, bool isMember})> people;
}

class DirectoryProfile {
  DirectoryProfile.fromJson(Json j) : userId = j['userId'], name = '${j['firstName']} ${j['lastName']}'.trim(), country = j['country'], city = j['city'], sector = j['sector'], skills = _strings(j['skills']), requestStatus = j['requestStatus'];
  final String userId, name, country;
  final String? city, sector, requestStatus;
  final List<String> skills;
  String get place => [city, country].whereType<String>().where((part) => part.isNotEmpty).join(', ');
}

class DirectoryCard {
  DirectoryCard.fromJson(Json j) : visible = j['visible'], blocked = j['blocked'], city = j['city'], sector = j['sector'], skills = _strings(j['skills']);
  final bool visible, blocked;
  final String? city, sector;
  final List<String> skills;
}

class Connection {
  Connection.fromJson(Json j) : id = j['id'], status = j['status'], incoming = j['incoming'], userId = j['userId'], name = '${j['firstName']} ${j['lastName']}'.trim(), country = j['country'], email = j['email'];
  final String id, status, userId, name, country;
  final bool incoming;
  final String? email;
}

class Notice {
  Notice.fromJson(Json j) : id = j['id'], type = j['type'], title = j['title'], body = j['body'] ?? '', link = j['link'], createdAt = DateTime.parse(j['createdAt']), read = j['readAt'] != null;
  final String id, type, title, body;
  final String? link;
  final DateTime createdAt;
  final bool read;
}

class PaymentState {
  PaymentState.fromJson(Json j) : kind = j['kind'], status = j['status'], amountCents = j['amountCents'], projectTitle = j['projectTitle'];
  final String kind, status;
  final int amountCents;
  final String? projectTitle;
}

const interestLabels = {'education': 'Éducation', 'environnement': 'Environnement', 'patrimoine': 'Patrimoine', 'sante': 'Santé', 'energie': 'Énergie', 'economie': 'Économie', 'culture': 'Culture'};
const newsLabels = {'projets': 'Projets', 'evenements': 'Événements', 'recompenses': 'Récompenses', 'association': 'Vie de l’association'};
const stageLabels = {'ongoing': 'En cours', 'upcoming': 'À venir', 'completed': 'Terminé'};
const statusLabels = {'draft': 'Brouillon', 'pending': 'À relire', 'published': 'En ligne', 'rejected': 'À corriger'};
