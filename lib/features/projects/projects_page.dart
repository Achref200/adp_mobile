import 'package:adp_mobile/core/design/glass.dart';
import 'package:adp_mobile/core/design/components.dart';
import 'package:adp_mobile/core/design/cover.dart';
import 'package:adp_mobile/core/design/motion.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:adp_mobile/core/format.dart';
import 'package:adp_mobile/data/models.dart';
import 'package:adp_mobile/features/news/news_page.dart';
import 'package:adp_mobile/features/news/share.dart';
import 'package:adp_mobile/state/app_cubits.dart';
import 'package:adp_mobile/state/load_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

class ProjectsPage extends StatefulWidget {
  const ProjectsPage({super.key});
  @override
  State<ProjectsPage> createState() => _ProjectsPageState();
}

class _ProjectsPageState extends State<ProjectsPage> {
  String? _stage;
  @override
  Widget build(BuildContext context) => Scaffold(
        extendBodyBehindAppBar: true, appBar: AdpBar(large: true, title: const Text('Projets')),
        body: BlocBuilder<ProjectsCubit, Loaded<List<Project>>>(
          builder: (context, state) {
            final stages = {for (final project in state.data ?? const <Project>[]) project.stage};
            return PageList(onRefresh: context.read<ProjectsCubit>().load, children: [
        const PageTitle('Projets'),
              if (stages.length > 1) FilterRow(options: {for (final entry in stageLabels.entries) if (stages.contains(entry.key)) entry.key: entry.value}, value: _stage, onChanged: (value) => setState(() => _stage = value)),
              LoadView(state, retry: context.read<ProjectsCubit>().load, skeleton: const Skeleton(height: 260, count: 3),
                  empty: const NothingYet(title: 'Bientôt ici', text: 'Les projets de l’association apparaîtront dès leur publication.', create: 'Publier un projet', type: 'projects'),
                  builder: (projects) => Column(children: [
                        for (final (index, project) in projects.where((project) => _stage == null || project.stage == _stage).indexed) Padding(key: ValueKey(project.id), padding: const EdgeInsets.only(bottom: Gap.xxl), child: Reveal(index: index, child: ProjectCard(project))),
                      ])),
            ]);
          },
        ),
      );
}

/// An empty list leads somewhere: the team writes the first one, everyone else sees what ADP does.
class NothingYet extends StatelessWidget {
  const NothingYet({super.key, required this.title, required this.text, required this.create, required this.type});
  final String title, text, create, type;
  @override
  Widget build(BuildContext context) {
    final isTeam = context.watch<SessionCubit>().state.user?.isTeam ?? false;
    return Blank(title: title, text: text, action: isTeam ? create : 'Découvrir ce que fait ADP', onAction: () => isTeam ? writeNew(context, type) : context.push('/adp'));
  }
}

/// Opens an empty page to write on, then shows the result everywhere.
Future<void> writeNew(BuildContext context, String type) async {
  final Future<void> Function() reload = switch (type) { 'news' => context.read<NewsCubit>().load, 'projects' => context.read<ProjectsCubit>().load, _ => context.read<EventsCubit>().load };
  await context.push('/studio/$type/edit');
  await reload();
}

/// "Tout" and one chip per value. Choosing the selected chip again shows everything.
class FilterRow extends StatelessWidget {
  const FilterRow({super.key, required this.options, required this.value, required this.onChanged, this.all = 'Tout'});
  final Map<String, String> options;
  final String? value;
  final String? all;
  final ValueChanged<String?> onChanged;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: Gap.l),
        child: Wrap(spacing: Gap.s, runSpacing: Gap.xs, children: [
          if (all != null) ChoiceChip(label: Text(all!), selected: value == null, onSelected: (_) => onChanged(null)),
          for (final entry in options.entries) ChoiceChip(label: Text(entry.value), selected: value == entry.key, onSelected: (on) { Haptic.tap(); onChanged(on || all == null ? entry.key : null); }),
        ]),
      );
}

class ProjectCard extends StatelessWidget {
  const ProjectCard(this.project, {super.key});
  final Project project;
  @override
  Widget build(BuildContext context) => Pressable(
        onTap: () => context.push('/projects/${project.id}'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Cover(url: project.cover, seed: project.title),
          const SizedBox(height: Gap.m),
          Text(project.title, style: context.t.titleLarge),
          const SizedBox(height: Gap.xs),
          Text(project.summary, style: context.t.bodyMedium!.copyWith(color: context.c.muted), maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: Gap.m),
          Progress(project),
        ]),
      );
}

/// How far the project is, in the words the team uses. Nothing is shown when nothing is known.
class Progress extends StatelessWidget {
  const Progress(this.project, {super.key});
  final Project project;
  @override
  Widget build(BuildContext context) {
    final stage = stageLabels[project.stage] ?? '';
    if (project.progress == 0 || project.stage != 'ongoing') return Text('$stage · ${project.location}', style: context.t.labelMedium);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [Expanded(child: Text('$stage · ${project.location}', style: context.t.labelMedium)), Text(percent(project.progress), style: context.t.titleSmall!.copyWith(color: context.c.action))]),
      const SizedBox(height: Gap.s),
      ExcludeSemantics(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: context.reduceMotion ? project.progress : 0, end: project.progress), duration: const Duration(milliseconds: 700), curve: Curves.easeOutCubic,
          builder: (_, value, __) => ClipRRect(borderRadius: BorderRadius.circular(3), child: LinearProgressIndicator(value: value)),
        ),
      ),
    ]);
  }
}

class ProjectPage extends StatelessWidget {
  const ProjectPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context) {
    final state = context.watch<ProjectsCubit>().state;
    final project = state.data?.where((project) => project.id == id).firstOrNull;
    if (project == null) return ContentMissing(state: state, retry: context.read<ProjectsCubit>().load);
    final related = (context.watch<NewsCubit>().state.data ?? const <Article>[]).where((article) => article.projectId == id).toList();
    final open = project.stage != 'completed';
    return Scaffold(
      extendBodyBehindAppBar: true, appBar: AdpBar(leading: const CloseTo(), actions: [ShareButton(project)]),
      extendBody: true, bottomNavigationBar: open ? BottomAction(child: FilledButton(onPressed: () => context.push('/donate?project=$id'), child: const Text('Soutenir ce projet'))) : null,
      body: PageList(children: [
        Cover(url: project.cover, seed: project.title),
        const SizedBox(height: Gap.xl),
        Semantics(header: true, child: Text(project.title, style: context.t.displaySmall)),
        const SizedBox(height: Gap.m),
        Text(project.summary, style: context.t.bodyLarge!.copyWith(color: context.c.muted)),
        const SizedBox(height: Gap.xl),
        Progress(project),
        if (project.raisedCents > 0 || (project.targetCents != null && open)) ...[const SizedBox(height: Gap.xl), _Funding(project)],
        if (project.body?.isNotEmpty ?? false) ...[const SizedBox(height: Gap.xl), Prose(project.body!)],
        if (project.milestones.isNotEmpty) ...[
          const SectionTitle('Les étapes'),
          for (final (index, step) in project.milestones.indexed) _Step(step, last: index == project.milestones.length - 1),
        ],
        if (project.beneficiaries.isNotEmpty) ...[
          const SectionTitle('Déjà concernés'),
          Wrap(spacing: Gap.s, runSpacing: Gap.s, children: [for (final name in project.beneficiaries) Tag(name)]),
        ],
        if (related.isNotEmpty) ...[
          const SectionTitle('Des nouvelles du projet'),
          for (final article in related) Padding(padding: const EdgeInsets.only(bottom: Gap.l), child: ArticleRow(article)),
        ],
      ]),
    );
  }
}

class _Funding extends StatelessWidget {
  const _Funding(this.project);
  final Project project;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(Gap.l), decoration: BoxDecoration(color: context.c.tint, borderRadius: Corner.control),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(project.targetCents == null ? '${euros(project.raisedCents)} réunis' : '${euros(project.raisedCents)} sur ${euros(project.targetCents!)}', style: context.t.titleLarge),
          if (project.donors > 0) Text('grâce à ${plural(project.donors, 'don')} dans l’application', style: context.t.bodySmall),
          if (project.targetCents != null) Padding(padding: const EdgeInsets.only(top: Gap.m), child: ExcludeSemantics(child: ClipRRect(borderRadius: BorderRadius.circular(3), child: LinearProgressIndicator(value: (project.raisedCents / project.targetCents!).clamp(0, 1), backgroundColor: context.c.surface)))),
        ]),
      );
}

class _Step extends StatelessWidget {
  const _Step(this.step, {required this.last});
  final Milestone step;
  final bool last;
  @override
  Widget build(BuildContext context) => Semantics(
        label: '${step.title}, ${step.done ? 'terminé' : 'à venir'}', excludeSemantics: true,
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Column(children: [
              Container(width: 26, height: 26, decoration: BoxDecoration(shape: BoxShape.circle, color: step.done ? context.c.action : null, border: Border.all(color: step.done ? context.c.action : context.c.line, width: 2)), child: step.done ? Icon(Icons.check_rounded, size: 16, color: context.c.onAction) : null),
              if (!last) Expanded(child: Container(width: 2, color: step.done ? context.c.action : context.c.line)),
            ]),
            const SizedBox(width: Gap.m),
            Expanded(child: Padding(padding: EdgeInsets.only(top: 2, bottom: last ? 0 : Gap.xl), child: Text(step.title, style: context.t.bodyMedium!.copyWith(color: step.done ? context.c.ink : context.c.muted)))),
          ]),
        ),
      );
}

/// Button that stays reachable at the bottom of a long page.
class BottomAction extends StatelessWidget {
  const BottomAction({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: const [0, .45], colors: [context.c.canvas.withValues(alpha: 0), context.c.canvas])),
        child: SafeArea(top: false, minimum: const EdgeInsets.only(bottom: Gap.m), child: Padding(padding: const EdgeInsets.fromLTRB(Gap.page, Gap.xl, Gap.page, 0), child: Center(heightFactor: 1, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: contentWidth), child: SizedBox(width: double.infinity, child: child))))),
      );
}

/// A detail page opened from a link before the list has arrived, or for something that has been removed.
class ContentMissing extends StatelessWidget {
  const ContentMissing({super.key, required this.state, required this.retry});
  final Loaded<Object> state;
  final VoidCallback retry;
  @override
  Widget build(BuildContext context) => Scaffold(
        extendBodyBehindAppBar: true, appBar: AdpBar(leading: const CloseTo()),
        body: PageList(children: [state.data == null ? LoadView(state, retry: retry, builder: (_) => const SizedBox.shrink()) : Blank(title: 'Cette page n’existe plus', text: 'Le contenu a été retiré ou déplacé.', action: 'Aller à l’accueil', onAction: () => context.go('/home'))]),
      );
}
