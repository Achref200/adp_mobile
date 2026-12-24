import 'package:adp_mobile/core/design/glass.dart';
import 'package:adp_mobile/core/design/components.dart';
import 'package:adp_mobile/core/design/cover.dart';
import 'package:adp_mobile/core/design/motion.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:adp_mobile/core/format.dart';
import 'package:adp_mobile/data/adp_api.dart';
import 'package:adp_mobile/data/models.dart';
import 'package:adp_mobile/features/news/share.dart';
import 'package:adp_mobile/features/referral/invite_code_field.dart';
import 'package:adp_mobile/state/load_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Inviting, in one page: my code, a way to send it, and what became of each invitation.
class ReferralPage extends StatelessWidget {
  const ReferralPage({super.key});
  @override
  Widget build(BuildContext context) => BlocProvider(
        create: (context) => LoadCubit<Referral>.direct(context.read<AdpApi>().referral)..load(),
        child: BlocBuilder<LoadCubit<Referral>, Loaded<Referral>>(builder: (context, state) {
          final load = context.read<LoadCubit<Referral>>().load;
          return Scaffold(
            extendBodyBehindAppBar: true, appBar: AdpBar(leading: const CloseTo(), title: const Text('Inviter un proche')),
            body: PageList(onRefresh: load, children: [LoadView(state, retry: load, skeleton: const Skeleton(height: 200, count: 2), builder: (referral) => _Body(referral, load))]),
          );
        }),
      );
}

class _Body extends StatelessWidget {
  const _Body(this.referral, this.reload);
  final Referral referral;
  final Future<void> Function() reload;

  String get _message => 'Rejoins-moi à l’Association Djerba Project ! ${referral.link == null ? 'Mon code d’invitation : ${referral.code}' : 'Mon invitation : ${referral.link} (code ${referral.code})'}';

  @override
  Widget build(BuildContext context) {
    final members = referral.people.where((person) => person.isMember).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ClipRRect(
        borderRadius: Corner.leaf,
        child: ColoredBox(
          color: context.c.deep,
          child: CustomPaint(
            painter: AdpMark(from: context.c.lime.withValues(alpha: .45), to: const Color(0xFF17717B), center: const Alignment(1.05, .1), size: 1),
            child: Padding(
              padding: const EdgeInsets.all(Gap.xl),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Votre code', style: context.t.bodyMedium!.copyWith(color: const Color(0xFFD6E8E6))),
                const SizedBox(height: Gap.xs),
                Semantics(label: 'Code ${referral.code.split('').join(' ')}', excludeSemantics: true, child: FittedBox(child: Text(referral.code, style: context.t.displaySmall!.copyWith(color: Colors.white, fontSize: 44, letterSpacing: 6)))),
                const SizedBox(height: Gap.l),
                Row(children: [
                  Expanded(child: Builder(builder: (button) => FilledButton.icon(onPressed: () => shareText(button, _message), icon: Icon(Icons.adaptive.share_rounded, size: 20), label: const Text('Envoyer'), style: FilledButton.styleFrom(backgroundColor: context.c.lime, foregroundColor: const Color(0xFF0A2A30))))),
                  const SizedBox(width: Gap.m),
                  IconButton.filled(
                    tooltip: 'Copier', onPressed: () async { await Clipboard.setData(ClipboardData(text: referral.link ?? referral.code)); if (context.mounted) say(context, referral.link == null ? 'Code copié' : 'Lien copié'); },
                    icon: const Icon(Icons.copy_rounded), style: IconButton.styleFrom(minimumSize: const Size(54, 54), backgroundColor: const Color(0xFF17606A), foregroundColor: Colors.white, shape: const RoundedRectangleBorder(borderRadius: Corner.control)),
                  ),
                ]),
              ]),
            ),
          ),
        ),
      ),
      const SizedBox(height: Gap.xl),
      if (referral.people.isEmpty) ...[
        const SectionTitle('Comment ça marche'),
        const Group(children: [
          ActionRow('Envoyez votre code', detail: 'Par message, ou à l’oral : il ne contient ni O ni 0.', icon: Icons.send_outlined),
          ActionRow('La personne crée son compte', detail: 'Votre code est déjà rempli si elle ouvre le lien.', icon: Icons.person_add_alt_1_outlined),
          ActionRow('Vous recevez une notification', detail: 'Au moment de l’inscription, puis de l’adhésion.', icon: Icons.notifications_none_rounded),
        ]),
      ] else ...[
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          RollingNumber(referral.people.length, style: context.t.displaySmall!.copyWith(color: context.c.action)),
          const SizedBox(width: Gap.s),
          Expanded(child: Text('${referral.people.length > 1 ? 'personnes ont rejoint' : 'personne a rejoint'} ADP grâce à vous${members == 0 ? '' : ', dont ${plural(members, 'adhésion')}'}', style: context.t.bodyMedium)),
        ]),
        const SizedBox(height: Gap.l),
        Group(children: [
          for (final person in referral.people)
            Padding(
              padding: const EdgeInsets.all(Gap.l),
              child: Row(children: [
                Initials(person.firstName),
                const SizedBox(width: Gap.m),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(person.firstName, style: context.t.titleMedium), Text('Inscription : ${recently(person.joinedAt).toLowerCase()}', style: context.t.bodySmall)])),
                if (person.isMember) const Tag('Adhésion validée', tone: Tone.good),
              ]),
            ),
        ]),
      ],
      const SectionTitle('Votre invitation'),
      if (referral.referrer != null)
        Note('${referral.referrer!.firstName} ${referral.referrer!.lastInitial}. vous a invité à rejoindre ADP.', icon: Icons.person_outline_rounded)
      else if (referral.canAddReferrer)
        Group(children: [ActionRow('Quelqu’un vous a invité ?', detail: 'Ajoutez son code, une seule fois, avant votre adhésion.', icon: Icons.card_giftcard_rounded, onTap: () => _add(context))])
      else
        const Note('Votre compte a été créé sans invitation.'),
    ]);
  }

  Future<void> _add(BuildContext context) async {
    final code = TextEditingController();
    final api = context.read<AdpApi>();
    var known = false;
    final person = await openSheet<Person>(context, title: 'Qui vous a invité ?', builder: (sheet) => StatefulBuilder(builder: (sheet, update) => Column(children: [
          InviteCodeField(controller: code, startOpen: true, onKnown: (value) => WidgetsBinding.instance.addPostFrameCallback((_) { if (sheet.mounted) update(() => known = value); })),
          ActionButton('Confirmer', onPressed: known ? () async { final person = await api.addReferrer(code.text); if (sheet.mounted) Navigator.pop(sheet, person); } : null),
        ])));
    if (person == null || !context.mounted) return;
    say(context, 'C’est noté : ${person.firstName} vous a invité.');
    await reload();
  }
}
