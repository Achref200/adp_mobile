import 'package:flutter/material.dart';

/// What ADP offers, from the association's brief. A service either opens its own
/// page in the app ([path]) or is presented and handled by the team ([topic]).
class Service {
  const Service(this.id, this.title, this.line, this.icon, {this.path, this.topic, this.intro = '', this.parts = const [], this.choose, this.choices = const [], this.note, this.ask = ''});
  final String id, title, line, intro, ask;
  final IconData icon;
  final String? path, topic, note;

  /// What it is made of: a name and a few words.
  final List<(String, String?)> parts;

  /// A question, and what the person can pick before writing to the team.
  final String? choose;
  final List<String> choices;
}

const services = [
  Service('donate', 'Faire un don', 'Sans créer de compte', Icons.favorite_rounded, path: '/donate'),
  Service('membership', 'Adhérer', 'Avec votre e-Pass', Icons.qr_code_2_rounded, path: '/membership'),
  Service('volunteering', 'Donner de son temps', 'Sur l’île ou à distance', Icons.handshake_outlined,
      topic: 'volunteering', intro: 'Choisissez le rythme qui vous convient. L’équipe vous répond pour trouver la bonne mission.',
      parts: [('Ponctuel', 'Pendant un événement'), ('Régulier', 'Quelques heures par mois'), ('À distance', 'Traduction, mentorat, communication')],
      choose: 'Où aimeriez-vous aider ?', choices: ['Éducation', 'Environnement', 'Logistique d’événements', 'Communication', 'Mentorat d’étudiants'], ask: 'Proposer mon aide'),
  Service('investment', 'Investir à Djerba', 'Huit secteurs', Icons.trending_up_rounded,
      topic: 'investment', intro: 'ADP met en relation celles et ceux qui veulent investir sur l’île avec des projets locaux, dans huit secteurs.',
      choose: 'Quels secteurs vous intéressent ?', choices: ['Startups', 'Projets agricoles', 'Tourisme durable', 'Solaire', 'Robotique', 'Intelligence artificielle', 'Méthanisation', 'PME locales'],
      note: 'Aucun placement et aucun paiement ne se font dans l’application. L’équipe vous recontacte.', ask: 'En parler à l’équipe'),
  Service('directory', 'Annuaire', 'La diaspora, par pays et métier', Icons.public_rounded, path: '/directory'),
  Service('summit', 'Djerba Diaspora Summit', 'Le rendez-vous annuel de la diaspora', Icons.groups_2_outlined,
      topic: 'summit', intro: 'Deux à trois jours pour se rencontrer, apprendre et lancer des projets ensemble.',
      parts: [('Conférences', null), ('Rencontres professionnelles', null), ('Forum des investisseurs', null), ('Forum des étudiants', null), ('Remise de trophées', null)],
      note: 'Les dates et le programme ne sont pas encore connus. Ils paraîtront dans l’agenda.', ask: 'Écrire au sujet du Summit'),
  Service('awards', 'Excellence Awards', 'Les parcours qui inspirent', Icons.emoji_events_outlined,
      topic: 'awards', intro: 'Les Djerba Excellence Awards distinguent des parcours de la diaspora. Proposez une personne, ou votre propre candidature.',
      choose: 'Dans quelle catégorie ?', choices: ['Entrepreneuriat', 'Recherche', 'Médecine', 'Ingénierie', 'Art', 'Sport'], ask: 'Proposer une candidature'),
  Service('referral', 'Inviter un proche', 'Avec votre code personnel', Icons.person_add_alt_1_outlined, path: '/referral'),
];

Service service(String id) => services.firstWhere((service) => service.id == id);
