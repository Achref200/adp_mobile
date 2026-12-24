import 'package:adp_mobile/core/design/glass.dart';
import 'package:adp_mobile/core/design/components.dart';
import 'package:adp_mobile/core/design/cover.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:adp_mobile/features/news/news_page.dart';
import 'package:adp_mobile/state/app_cubits.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

/// Texts that describe what this app really does. The bureau must read and approve them before release
/// (docs/STORE_COMPLIANCE.md): legal form, registered office and governing law are for the association to state.
const _documents = {
  'privacy': ('Confidentialité', '''
Cette page dit quelles données l’Association Djerba Project (ADP) garde, pourquoi, et comment les reprendre ou les effacer.

## Ce que nous gardons
Votre nom, votre e-mail, votre pays et vos centres d’intérêt, si vous créez un compte. Votre demande d’adhésion et son état. Vos dons : montant, date, projet et e-mail. Vos inscriptions aux événements. La personne qui vous a invité. Vos messages à l’équipe. Votre ville, votre métier et vos compétences, seulement si vous remplissez votre fiche d’annuaire.

## À quoi cela sert
À faire fonctionner votre compte, à traiter votre adhésion et vos dons, à vous répondre et à vous prévenir. Nous ne vendons rien, nous n’affichons pas de publicité et nous ne suivons pas votre activité dans d’autres applications.

## L’annuaire
Votre fiche est cachée tant que vous ne l’affichez pas. Elle ne montre jamais votre e-mail : il n’est partagé qu’avec une personne dont vous acceptez la demande, ou qui accepte la vôtre.

## Les invitations
La personne dont vous avez utilisé le code voit votre prénom, la date de création de votre compte et si votre adhésion est validée. Rien d’autre.

## Qui d’autre reçoit des données
HelloAsso, pour les paiements : votre carte est saisie chez eux et ADP ne la voit jamais. Google ou Apple, si vous choisissez de vous connecter avec eux. Google Firebase, pour livrer les notifications si vous les activez. Les prestataires qui hébergent le serveur et envoient les e-mails de l’association.

## Combien de temps
Tant que votre compte existe. À sa suppression, vos informations personnelles sont effacées immédiatement. Les lignes de paiement sont gardées sans votre nom, pour la comptabilité de l’association.

## Vos droits
Dans Profil puis Réglages, vous pouvez copier toutes vos données ou supprimer votre compte. Pour corriger, vous opposer à un usage ou poser une question, écrivez à l’équipe. Si la réponse ne vous convient pas, vous pouvez saisir l’autorité de protection des données de votre pays.
'''),
  'terms': ('Conditions d’utilisation', '''
Ces conditions s’appliquent à l’application de l’Association Djerba Project (ADP).

## Votre compte
Donnez des informations exactes et gardez votre mot de passe pour vous. Un compte est personnel.

## L’adhésion
Envoyer une demande et régler la cotisation ne suffit pas à devenir adhérent : le bureau examine chaque demande. En cas de refus après paiement, l’équipe vous contacte pour le remboursement. L’adhésion n’est jamais renouvelée automatiquement.

## Les dons
Ils sont libres et passent par HelloAsso. Un don fait pour un projet lui est destiné. Pour une erreur de montant, écrivez à l’équipe. Les reçus et leur valeur fiscale dépendent de la situation de l’association et de votre pays.

## L’annuaire et les échanges
Restez respectueux. Sont interdits : les propos haineux, le harcèlement, la publicité, les fausses identités et l’usage des coordonnées d’une personne sans son accord. Il n’y a aucune tolérance pour ces contenus : vous pouvez signaler ou bloquer une personne depuis sa fiche, et l’équipe peut masquer une fiche.

## Les invitations
Partagez votre code avec des personnes que vous connaissez. Il ne donne droit à aucune somme d’argent.

## Les contenus
Les textes et photos publiés par l’équipe appartiennent à l’association ou à leurs auteurs. Vous pouvez partager les liens librement.
'''),
  'about': ('À propos', '''
L’Association Djerba Project rassemble des personnes qui agissent pour l’île de Djerba, sur place et dans le monde : écoles, environnement, patrimoine, entraide.

Cette application permet de suivre ses projets, de les soutenir, d’adhérer et de rencontrer la communauté.

Contour de l’île dans la présentation : © les contributeurs d’OpenStreetMap, licence ODbL.
'''),
  'delete-account': ('Supprimer mon compte', '''
Vous pouvez supprimer votre compte ADP à tout moment, dans l’application ou sur cette page.

## Comment faire
Connectez-vous, ouvrez Profil, puis Réglages, puis « Supprimer mon compte ». La suppression est immédiate.

## Ce qui est effacé
Votre nom, votre e-mail, votre pays, votre mot de passe, votre adhésion et votre e-Pass, votre fiche d’annuaire, vos contacts et vos notifications.

## Ce qui est gardé
Les lignes de paiement, sans votre nom, pour la comptabilité de l’association.

## Vous n’avez plus accès à votre compte ?
Écrivez à l’équipe depuis l’adresse e-mail du compte, sujet « Mon compte ».
'''),
};

class LegalPage extends StatelessWidget {
  const LegalPage(this.document, {super.key});
  final String document;
  @override
  Widget build(BuildContext context) {
    final (title, text) = _documents[document] ?? _documents['about']!;
    final deletion = document == 'delete-account';
    final signedIn = context.watch<SessionCubit>().state.signedIn;
    return Scaffold(
      extendBodyBehindAppBar: true, appBar: AdpBar(leading: const CloseTo()),
      body: PageList(children: [
        if (!_documents.containsKey(document) || document == 'about') Align(alignment: Alignment.centerLeft, child: ExcludeSemantics(child: SizedBox.square(dimension: 96, child: CustomPaint(painter: AdpMark(from: context.c.lime, to: context.c.action, center: Alignment.center, size: .95))))),
        if (!_documents.containsKey(document) || document == 'about') const SizedBox(height: Gap.l),
        Semantics(header: true, child: Text(title, style: context.t.displaySmall)),
        const SizedBox(height: Gap.xl),
        Prose(text),
        if (deletion) ...[ActionButton(signedIn ? 'Ouvrir les réglages' : 'Me connecter', onPressed: () async { context.push('/settings'); }), const SizedBox(height: Gap.m)],
        if (document == 'about') ...[Group(children: [ActionRow('Revoir la présentation', icon: Icons.play_circle_outline_rounded, onTap: () => context.go('/welcome'))]), const SizedBox(height: Gap.m)],
        if (document == 'about')
          Group(children: [ActionRow('Licences des logiciels utilisés', icon: Icons.code_rounded, onTap: () => showLicensePage(context: context, applicationName: 'ADP'))])
        else
          ActionButton('Écrire à l’équipe', quiet: true, onPressed: () async { context.push('/contact?topic=account'); }),
      ]),
    );
  }
}
