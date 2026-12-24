import 'package:adp_mobile/core/design/glass.dart';
import 'dart:async';
import 'package:adp_mobile/core/design/components.dart';
import 'package:adp_mobile/core/design/cover.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:adp_mobile/core/format.dart';
import 'package:adp_mobile/core/platform/links.dart';
import 'package:adp_mobile/data/adp_api.dart';
import 'package:adp_mobile/data/models.dart';
import 'package:adp_mobile/features/profile/contact_page.dart';
import 'package:adp_mobile/state/app_cubits.dart';
import 'package:adp_mobile/state/load_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

const _roles = {'member': ('Compte simple', 'Aucun droit particulier'), 'editor': ('Rédaction', 'Écrit, sans mettre en ligne ; vérifie les e-Pass'), 'admin': ('Administration', 'Tous les droits, y compris les adhésions et les rôles')};

class AdminPeoplePage extends StatefulWidget {
  const AdminPeoplePage({super.key});
  @override
  State<AdminPeoplePage> createState() => _AdminPeoplePageState();
}

class _AdminPeoplePageState extends State<AdminPeoplePage> {
  final _query = TextEditingController();
  late final _list = LoadCubit<List<Json>>.direct(() => context.read<AdpApi>().people(_query.text.trim()))..load();
  Timer? _wait;

  @override
  void dispose() {
    _wait?.cancel();
    _query.dispose();
    _list.close();
    super.dispose();
  }

  Future<void> _open(Json person) async {
    final api = context.read<AdpApi>();
    final self = person['id'] == context.read<SessionCubit>().state.user?.id;
    await openSheet<void>(context, title: person['name'], builder: (sheet) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SelectableText(person['email'], style: sheet.t.bodyMedium),
          Text('${person['country']} · compte créé le ${longDate(DateTime.parse(person['createdAt']))}${person['invited'] == 0 ? '' : ' · ${plural(person['invited'], 'invitation')}'}', style: sheet.t.bodySmall),
          const SizedBox(height: Gap.xl),
          Text('Rôle', style: sheet.t.titleSmall),
          const SizedBox(height: Gap.s),
          if (self)
            const Note('Une autre personne de l’administration peut changer votre rôle.')
          else
            RadioGroup<String>(
              groupValue: person['role'],
              onChanged: (role) async {
                if (role == null) return;
                if (role == 'admin' && !await confirm(sheet, title: 'Donner tous les droits ?', text: '${person['name']} pourra valider les adhésions, exporter les données et changer les rôles.', action: 'Donner les droits')) return;
                if (!sheet.mounted) return;
                if (await attempt(sheet, () => api.setRole(person['id'], role)) && sheet.mounted) Navigator.pop(sheet);
              },
              child: Group(children: [for (final MapEntry(:key, value: (title, detail)) in _roles.entries) RadioListTile<String>(value: key, title: Text(title), subtitle: Text(detail))]),
            ),
          const SizedBox(height: Gap.l),
          Group(children: [
            SwitchListTile(value: person['directoryBlocked'] == true, title: const Text('Masquer de l’annuaire'), subtitle: const Text('Quel que soit son propre choix'), onChanged: (value) async {
              if (await attempt(sheet, () => api.hideFromDirectory(person['id'], blocked: value)) && sheet.mounted) Navigator.pop(sheet);
            }),
          ]),
        ]));
    if (mounted) await _list.load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        extendBodyBehindAppBar: true, appBar: AdpBar(leading: const CloseTo(), title: const Text('Comptes et rôles')),
        body: PageList(onRefresh: _list.load, children: [
          Semantics(label: 'Rechercher un compte', child: TextField(controller: _query, onChanged: (_) { _wait?.cancel(); _wait = Timer(const Duration(milliseconds: 300), _list.load); }, decoration: const InputDecoration(hintText: 'Nom, e-mail ou pays', prefixIcon: Icon(Icons.search_rounded)))),
          const SizedBox(height: Gap.xl),
          BlocBuilder<LoadCubit<List<Json>>, Loaded<List<Json>>>(
            bloc: _list,
            builder: (context, state) => LoadView(state, retry: _list.load, empty: const Blank(title: 'Aucun compte', text: 'Rien ne correspond à cette recherche.'), builder: (people) => Group(children: [
                  for (final person in people)
                    ListTile(
                      onTap: () => _open(person), leading: Initials(person['name']), title: Text(person['name']), subtitle: Text(person['email'], overflow: TextOverflow.ellipsis),
                      trailing: person['role'] != 'member' ? Tag(_roles[person['role']]!.$1) : person['isMember'] == true ? const Tag('Adhésion', tone: Tone.good) : null,
                    ),
                ])),
          ),
        ]),
      );
}

class AdminMessagesPage extends StatelessWidget {
  const AdminMessagesPage({super.key});
  @override
  Widget build(BuildContext context) => _AdminList(
        title: 'Messages reçus', fetch: context.read<AdpApi>().messages, empty: const Blank(title: 'Aucun message', text: 'Les messages envoyés depuis l’application arrivent ici.'),
        item: (context, message, reload) => Padding(
          padding: const EdgeInsets.all(Gap.l),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [Expanded(child: Text(message['name'], style: context.t.titleMedium)), Tag(contactTopics[message['topic']] ?? message['topic'])]),
            Text('${message['email']} · ${recently(DateTime.parse(message['createdAt']))}', style: context.t.bodySmall),
            const SizedBox(height: Gap.m),
            SelectableText(message['body'], style: context.t.bodyMedium),
            const SizedBox(height: Gap.s),
            Wrap(spacing: Gap.s, children: [
              TextButton(onPressed: () => openOutside(Uri(scheme: 'mailto', path: message['email'], query: 'subject=${Uri.encodeComponent('Votre message à ADP')}')), child: const Text('Répondre par e-mail')),
              if (message['handledAt'] == null) TextButton(onPressed: () async { await attempt(context, () => context.read<AdpApi>().handleMessage(message['id']), done: 'Classé'); await reload(); }, child: const Text('Marquer traité')) else const Padding(padding: EdgeInsets.all(Gap.m), child: Text('Traité')),
            ]),
          ]),
        ),
      );
}

class AdminReportsPage extends StatelessWidget {
  const AdminReportsPage({super.key});
  @override
  Widget build(BuildContext context) => _AdminList(
        title: 'Signalements', fetch: context.read<AdpApi>().reports, empty: const Blank(title: 'Aucun signalement', text: 'Les fiches signalées dans l’annuaire apparaissent ici.'),
        item: (context, report, reload) {
          Future<void> resolve(bool hide) async {
            await context.read<AdpApi>().resolveReport(report['id'], hide: hide);
            if (context.mounted) say(context, hide ? 'Fiche masquée' : 'Signalement classé');
            await reload();
          }

          return Padding(
            padding: const EdgeInsets.all(Gap.l),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(report['reportedName'], style: context.t.titleMedium),
              Text('Signalé par ${report['reporterName']} · ${recently(DateTime.parse(report['createdAt']))}', style: context.t.bodySmall),
              const SizedBox(height: Gap.m),
              SelectableText(report['reason'], style: context.t.bodyMedium),
              const SizedBox(height: Gap.l),
              Row(children: [Expanded(child: ActionButton('Classer', quiet: true, onPressed: () => resolve(false))), const SizedBox(width: Gap.m), Expanded(child: ActionButton('Masquer', danger: true, onPressed: () => resolve(true)))]),
            ]),
          );
        },
      );
}

class _AdminList extends StatelessWidget {
  const _AdminList({required this.title, required this.fetch, required this.empty, required this.item});
  final String title;
  final Future<List<Json>> Function() fetch;
  final Widget empty;
  final Widget Function(BuildContext context, Json item, Future<void> Function() reload) item;
  @override
  Widget build(BuildContext context) => BlocProvider(
        create: (_) => LoadCubit<List<Json>>.direct(fetch)..load(),
        child: BlocBuilder<LoadCubit<List<Json>>, Loaded<List<Json>>>(builder: (context, state) {
          final load = context.read<LoadCubit<List<Json>>>().load;
          return Scaffold(extendBodyBehindAppBar: true, appBar: AdpBar(leading: const CloseTo(), title: Text(title)), body: PageList(onRefresh: load, children: [LoadView(state, retry: load, empty: empty, builder: (items) => Group(children: [for (final entry in items) KeyedSubtree(key: ValueKey(entry['id']), child: item(context, entry, load))]))]));
        }),
      );
}
