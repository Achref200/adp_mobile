import 'package:adp_mobile/core/design/glass.dart';
import 'package:adp_mobile/core/design/components.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:adp_mobile/core/format.dart';
import 'package:adp_mobile/data/adp_api.dart';
import 'package:adp_mobile/data/models.dart';
import 'package:adp_mobile/features/projects/projects_page.dart';
import 'package:adp_mobile/state/app_cubits.dart';
import 'package:adp_mobile/state/load_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

const contentTypes = {'news': ('Actualités', 'Nouvelle actualité'), 'projects': ('Projets', 'Nouveau projet'), 'events': ('Événements', 'Nouvel événement')};
Tone statusTone(String status) => switch (status) { 'published' => Tone.good, 'pending' => Tone.warn, 'rejected' => Tone.bad, _ => Tone.calm };

/// Where the team writes and the administrators proofread. Same list for both; the server decides who sees what.
class StudioPage extends StatefulWidget {
  const StudioPage({super.key, this.status});
  final String? status;
  @override
  State<StudioPage> createState() => _StudioPageState();
}

class _StudioPageState extends State<StudioPage> {
  late final _lists = {for (final type in contentTypes.keys) type: LoadCubit<List<Content>>.direct(() => context.read<AdpApi>().managed(type))..load()};
  late String? _status = widget.status;

  @override
  void dispose() {
    for (final list in _lists.values) {
      list.close();
    }
    super.dispose();
  }

  Future<void> _edit(String type, [Content? content]) async {
    if (await context.push<bool>('/studio/$type/edit', extra: content) != true || !mounted) return;
    // The public pages show the change at once.
    await Future.wait([_lists[type]!.load(), switch (type) { 'news' => context.read<NewsCubit>().load(), 'projects' => context.read<ProjectsCubit>().load(), _ => context.read<EventsCubit>().load() }]);
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: contentTypes.length,
        child: Scaffold(
          extendBodyBehindAppBar: true, appBar: AdpBar(leading: const CloseTo(), title: const Text('Publier'), bottom: TabBar(tabs: [for (final (name, _) in contentTypes.values) Tab(text: name)])),
          floatingActionButton: Builder(builder: (context) {
            final tabs = DefaultTabController.of(context);
            return AnimatedBuilder(animation: tabs, builder: (_, __) { final MapEntry(:key, value: (_, create)) = contentTypes.entries.elementAt(tabs.index); return FloatingActionButton.extended(onPressed: () => _edit(key), icon: const Icon(Icons.add_rounded), label: Text(create)); });
          }),
          body: TabBarView(children: [
            for (final MapEntry(key: type, value: list) in _lists.entries)
              BlocBuilder<LoadCubit<List<Content>>, Loaded<List<Content>>>(bloc: list, builder: (context, state) {
                final items = state.data ?? const <Content>[];
                final used = {for (final item in items) item.status};
                final shown = [for (final item in items) if (_status == null || item.status == _status || !used.contains(_status)) item];
                return PageList(top: Gap.l, onRefresh: list.load, children: [
                  if (used.length > 1) FilterRow(options: {for (final entry in statusLabels.entries) if (used.contains(entry.key)) entry.key: '${entry.value} (${items.where((item) => item.status == entry.key).length})'}, value: used.contains(_status) ? _status : null, onChanged: (value) => setState(() => _status = value)),
                  LoadView(state, retry: list.load, empty: const Blank(title: 'Rien pour l’instant', text: 'Votre premier texte commence avec le bouton en bas de l’écran.'), builder: (_) => Group(children: [
                        for (final item in shown)
                          ListTile(
                            onTap: () => _edit(type, item), title: Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                            subtitle: Text([if (item.authorName?.isNotEmpty ?? false) item.authorName!, if (item.updatedAt != null) recently(item.updatedAt!)].join(' · ')),
                            trailing: Tag(statusLabels[item.status] ?? item.status, tone: statusTone(item.status)),
                          ),
                      ])),
                  const SizedBox(height: 72),
                ]);
              }),
          ]),
        ),
      );
}
