import 'package:adp_mobile/core/design/glass.dart';
import 'dart:async';
import 'package:adp_mobile/core/design/components.dart';
import 'package:adp_mobile/core/design/cover.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:adp_mobile/data/adp_api.dart';
import 'package:adp_mobile/data/models.dart';
import 'package:adp_mobile/state/load_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

/// People who chose to be found. No e-mail is shown before the other person agrees.
class DirectoryPage extends StatefulWidget {
  const DirectoryPage({super.key});
  @override
  State<DirectoryPage> createState() => _DirectoryPageState();
}

class _DirectoryPageState extends State<DirectoryPage> {
  final _query = TextEditingController();
  late final _people = LoadCubit<List<DirectoryProfile>>.direct(() => context.read<AdpApi>().directory(_query.text))..load();
  Timer? _wait;

  @override
  void dispose() {
    _wait?.cancel();
    _query.dispose();
    _people.close();
    super.dispose();
  }

  void _search(String _) {
    _wait?.cancel();
    _wait = Timer(const Duration(milliseconds: 300), _people.load);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        extendBodyBehindAppBar: true, appBar: AdpBar(leading: const CloseTo(), title: const Text('Annuaire'), actions: [IconButton(tooltip: 'Demandes de contact', onPressed: () => context.push('/directory/requests'), icon: const Icon(Icons.people_outline_rounded)), const SizedBox(width: Gap.s)]),
        body: PageList(onRefresh: _people.load, children: [
          Semantics(label: 'Rechercher dans l’annuaire', child: TextField(controller: _query, onChanged: _search, textInputAction: TextInputAction.search, decoration: const InputDecoration(hintText: 'Nom, pays, ville, compétence…', prefixIcon: Icon(Icons.search_rounded)))),
          const SizedBox(height: Gap.l),
          Group(children: [ActionRow('Ma fiche', detail: 'Choisir si je suis visible, et ce que je montre', icon: Icons.badge_outlined, onTap: () => context.push('/directory/me'))]),
          const SizedBox(height: Gap.xl),
          BlocBuilder<LoadCubit<List<DirectoryProfile>>, Loaded<List<DirectoryProfile>>>(
            bloc: _people,
            builder: (context, state) => LoadView(state, retry: _people.load,
                empty: _query.text.trim().isEmpty ? const Blank(title: 'L’annuaire se remplit', text: 'Seules les personnes qui l’ont choisi y figurent. Vous pouvez être parmi les premières.') : const Blank(title: 'Personne ne correspond', text: 'Essayez un autre mot, ou un pays.'),
                builder: (people) => Group(children: [for (final person in people) _Person(person, _people.load)])),
          ),
        ]),
      );
}

class _Person extends StatelessWidget {
  const _Person(this.person, this.reload);
  final DirectoryProfile person;
  final Future<void> Function() reload;

  Future<void> _open(BuildContext context) => openSheet<void>(context, title: person.name, builder: (sheet) {
        final api = context.read<AdpApi>();
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text([if (person.sector?.isNotEmpty ?? false) person.sector!, person.place].join(' · '), style: sheet.t.bodyMedium!.copyWith(color: sheet.c.muted)),
          if (person.skills.isNotEmpty) ...[const SizedBox(height: Gap.l), Wrap(spacing: Gap.s, runSpacing: Gap.s, children: [for (final skill in person.skills) Tag(skill)])],
          const SizedBox(height: Gap.xl),
          switch (person.requestStatus) {
            'pending' => const Note('Votre demande est envoyée. Cette personne choisit d’y répondre ou non.'),
            'accepted' => Note('Vous êtes en contact.', tone: Tone.good, action: 'Voir son e-mail', onAction: () { Navigator.pop(sheet); context.push('/directory/requests'); }),
            'declined' => const Note('Cette personne n’a pas donné suite à votre demande.'),
            _ => ActionButton('Demander le contact', onPressed: () async {
                await api.connect(person.userId);
                if (sheet.mounted) Navigator.pop(sheet);
                if (context.mounted) say(context, 'Demande envoyée à ${person.name}');
                await reload();
              }),
          },
          if (person.requestStatus == null) Padding(padding: const EdgeInsets.only(top: Gap.m), child: Text('Vos e-mails ne sont échangés que si cette personne accepte.', style: sheet.t.bodySmall, textAlign: TextAlign.center)),
          const SizedBox(height: Gap.l),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            TextButton(style: TextButton.styleFrom(foregroundColor: sheet.c.muted), child: const Text('Signaler'), onPressed: () async {
              Navigator.pop(sheet);
              final reason = await askText(context, title: 'Signaler cette fiche', label: 'Que se passe-t-il ?', action: 'Envoyer le signalement', helper: 'L’équipe ADP lit chaque signalement. La personne n’est pas prévenue.');
              if (reason == null || !context.mounted) return;
              await attempt(context, () => api.report(person.userId, reason), done: 'Signalement envoyé. Merci.');
            }),
            TextButton(style: TextButton.styleFrom(foregroundColor: sheet.c.danger), child: const Text('Bloquer'), onPressed: () async {
              Navigator.pop(sheet);
              if (!await confirm(context, title: 'Bloquer ${person.name} ?', text: 'Vous ne vous verrez plus dans l’annuaire et vous ne pourrez plus vous contacter.', action: 'Bloquer', danger: true) || !context.mounted) return;
              await attempt(context, () => api.block(person.userId), done: '${person.name} ne vous verra plus.');
              await reload();
            }),
          ]),
        ]);
      });

  @override
  Widget build(BuildContext context) => ListTile(
        onTap: () => _open(context), leading: Initials(person.name), title: Text(person.name),
        subtitle: Text([if (person.sector?.isNotEmpty ?? false) person.sector!, person.place].join(' · '), maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: switch (person.requestStatus) { 'accepted' => const Tag('En contact', tone: Tone.good), 'pending' => const Tag('Demandé'), _ => Icon(Icons.chevron_right_rounded, color: context.c.muted) },
      );
}
