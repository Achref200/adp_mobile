import 'package:adp_mobile/core/design/glass.dart';
import 'package:adp_mobile/core/design/components.dart';
import 'package:adp_mobile/core/design/cover.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:adp_mobile/data/models.dart';
import 'package:adp_mobile/state/app_cubits.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});
  @override
  Widget build(BuildContext context) {
    final user = context.watch<SessionCubit>().state.user;
    final membership = context.watch<MemberCubit>().state.membership;
    ActionRow go(String title, IconData icon, String path, {String? detail}) => ActionRow(title, icon: icon, detail: detail, onTap: () => context.push(path));
    final about = [
      go('Écrire à l’équipe', Icons.mail_outline_rounded, '/contact'), go('Confidentialité', Icons.shield_outlined, '/legal/privacy'),
      go('Conditions d’utilisation', Icons.description_outlined, '/legal/terms'), go('Ce que fait ADP', Icons.volunteer_activism_outlined, '/adp'), go('À propos d’ADP', Icons.info_outline_rounded, '/legal/about'),
    ];
    return Scaffold(
      extendBodyBehindAppBar: true, appBar: AdpBar(large: true, title: const Text('Profil')),
      body: PageList(children: [
        const PageTitle('Profil'),
        if (user == null) ...[
          Text('Votre compte garde votre adhésion, vos dons et vos inscriptions au même endroit.', style: context.t.bodyLarge),
          const SizedBox(height: Gap.xl),
          ActionButton('Créer un compte', onPressed: () async { context.push('/register'); }),
          const SizedBox(height: Gap.m),
          ActionButton('Se connecter', quiet: true, onPressed: () async { context.push('/login'); }),
          const SizedBox(height: Gap.xxl),
          Group(children: about),
        ] else ...[
          Row(children: [
            Initials(user.name, size: 68),
            const SizedBox(width: Gap.l),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(user.name, style: context.t.headlineSmall),
                Text(user.email, style: context.t.bodySmall),
                const SizedBox(height: Gap.s),
                Wrap(spacing: Gap.s, runSpacing: Gap.xs, children: [
                  _status(membership),
                  if (user.isTeam) Tag(user.isAdmin ? 'Administration' : 'Rédaction'),
                ]),
              ]),
            ),
          ]),
          const SizedBox(height: Gap.xl),
          if (user.isTeam) ...[
            Group(children: [
              go('Publier', Icons.edit_note_rounded, '/studio', detail: 'Actualités, projets et événements'),
              if (user.isAdmin) go('Administration', Icons.admin_panel_settings_outlined, '/admin', detail: 'Adhésions, comptes, messages, signalements'),
            ]),
            const SizedBox(height: Gap.l),
          ],
          Group(children: [
            go('Mon adhésion', Icons.card_membership_rounded, '/membership'), go('Mes dons', Icons.favorite_border_rounded, '/donations'),
            go('Inviter un proche', Icons.person_add_alt_1_outlined, '/referral'), go('Annuaire', Icons.people_outline_rounded, '/directory'),
          ]),
          const SizedBox(height: Gap.l),
          Group(children: [go('Mes informations', Icons.person_outline_rounded, '/me'), go('Réglages', Icons.tune_rounded, '/settings', detail: 'Apparence, notifications, mot de passe')]),
          const SizedBox(height: Gap.l),
          Group(children: about),
        ],
      ]),
    );
  }

  Tag _status(Membership? membership) => switch (membership) {
        Membership(active: true) => const Tag('Adhésion à jour', tone: Tone.good),
        Membership(inReview: true) || Membership(status: 'submitted') => const Tag('Adhésion en cours', tone: Tone.warn),
        _ => const Tag('Sympathisant'),
      };
}
