import 'package:adp_mobile/core/design/components.dart';
import 'package:adp_mobile/core/design/cover.dart';
import 'package:adp_mobile/core/design/glass.dart';
import 'package:adp_mobile/core/design/motion.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:adp_mobile/data/models.dart';
import 'package:adp_mobile/features/projects/projects_page.dart';
import 'package:adp_mobile/features/services/services.dart';
import 'package:adp_mobile/state/app_cubits.dart';
import 'package:adp_mobile/state/load_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

/// Everything ADP does: its works by field, then its services.
class ServicesPage extends StatelessWidget {
  const ServicesPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        extendBodyBehindAppBar: true,
        appBar: const AdpBar(large: true, leading: CloseTo(), title: Text('Ce que fait ADP')),
        body: PageList(onRefresh: context.read<ProjectsCubit>().load, children: [
          const PageTitle('Ce que fait ADP'),
          Text('Des réalisations à Djerba, et des services pour toute la diaspora.', style: context.t.bodyLarge!.copyWith(color: context.c.muted)),
          const SectionTitle('Nos réalisations'),
          BlocBuilder<ProjectsCubit, Loaded<List<Project>>>(
            builder: (context, state) => LoadView(state, retry: context.read<ProjectsCubit>().load, skeleton: const Skeleton(height: 88, count: 3), empty: const Blank(title: 'Bientôt ici', text: 'Les réalisations apparaîtront dès leur publication.'), builder: (projects) {
              final fields = {for (final project in projects) project.category};
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final field in fields) ...[
                  Padding(padding: const EdgeInsets.only(bottom: Gap.m), child: Semantics(header: true, child: Text(field, style: context.t.titleMedium!.copyWith(color: context.c.action)))),
                  for (final (index, project) in projects.where((project) => project.category == field).indexed) Reveal(index: index, child: Padding(padding: const EdgeInsets.only(bottom: Gap.l), child: _WorkRow(project))),
                  const SizedBox(height: Gap.s),
                ],
              ]);
            }),
          ),
          const SectionTitle('Nos services'),
          const ServiceMosaic(rows: [['donate', 'membership', 'volunteering'], ['summit'], ['directory', 'investment'], ['awards', 'referral']]),
        ]),
      );
}

class _WorkRow extends StatelessWidget {
  const _WorkRow(this.project);
  final Project project;
  @override
  Widget build(BuildContext context) => Pressable(
        onTap: () => context.push('/projects/${project.id}'),
        child: Row(children: [
          SizedBox(width: 84, child: Cover(url: project.cover, seed: project.title, aspect: 1)),
          const SizedBox(width: Gap.l),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(project.title, style: context.t.titleMedium),
              const SizedBox(height: 2),
              Text([stageLabels[project.stage] ?? '', project.location].where((part) => part.isNotEmpty).join(' · '), style: context.t.bodySmall),
            ]),
          ),
          Icon(Icons.chevron_right_rounded, color: context.c.muted),
        ]),
      );
}

/// Tiles of different sizes. A row of three is one tall tile beside two others.
/// With large text, every tile takes the full width.
class ServiceMosaic extends StatelessWidget {
  const ServiceMosaic({super.key, required this.rows});
  final List<List<String>> rows;
  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(14) > 19;
    const gap = SizedBox(width: Gap.m, height: Gap.m);
    Widget tile(String id, {double height = 132}) => _Tile(service(id), height: height);
    if (large) return Column(children: [for (final id in rows.expand((row) => row)) Padding(padding: const EdgeInsets.only(bottom: Gap.m), child: tile(id, height: 96))]);
    return Column(children: [
      for (final row in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: Gap.m),
          child: switch (row) {
            [final one] => tile(one, height: 148),
            [final one, final two] => IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(child: tile(one)), gap, Expanded(child: tile(two))])),
            _ => IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(child: tile(row[0])), gap,
                  Expanded(child: Column(children: [Expanded(child: tile(row[1])), gap, Expanded(child: tile(row[2]))])),
                ]),
              ),
          },
        ),
    ]);
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.service, {required this.height});
  final Service service;
  final double height;

  /// Colour, logo colours and position, per service: fixed, so that each one is recognised.
  (Color, Color, Color, Color, Alignment, double) _look(BuildContext context) {
    final c = context.c;
    const night = Color(0xFF0A2A30);
    return switch (service.id) {
      'donate' => (c.lime, night, const Color(0xFFD3EB82), const Color(0xFF9CC23A), const Alignment(.5, .55), 1.25),
      'summit' => (c.deep, Colors.white, const Color(0xFF8DBB3F), const Color(0xFF1C7C82), const Alignment(.95, .1), 1.7),
      'investment' => (const Color(0xFF17606A), Colors.white, const Color(0xFF4FA79F), const Color(0xFF0F4751), const Alignment(1, 1), 1.2),
      _ => (c.tint, c.ink, c.action.withValues(alpha: .16), c.action.withValues(alpha: .3), const Alignment(1.05, 1.1), 1.05),
    };
  }

  @override
  Widget build(BuildContext context) {
    final (ground, ink, from, to, center, size) = _look(context);
    return Pressable(
      onTap: () => context.push(service.path ?? '/adp/${service.id}'),
      child: ClipRRect(
        borderRadius: Corner.leaf,
        child: CustomPaint(
          painter: AdpMark(from: from, to: to, center: center, size: size, ground: ground),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: height, minWidth: double.infinity),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Gap.l, Gap.l, Gap.l, Gap.l),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(service.icon, color: ink, size: 26),
                const SizedBox(height: Gap.m),
                Text(service.title, style: context.t.titleMedium!.copyWith(color: ink)),
                const SizedBox(height: 2),
                Text(service.line, style: context.t.bodySmall!.copyWith(color: ink.withValues(alpha: .86))),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// A service handled by people: what it is, what to choose, and a message already started.
class ServicePage extends StatefulWidget {
  const ServicePage(this.service, {super.key});
  final Service service;
  @override
  State<ServicePage> createState() => _ServicePageState();
}

class _ServicePageState extends State<ServicePage> {
  final _chosen = <String>{};
  @override
  Widget build(BuildContext context) {
    final it = widget.service;
    return Scaffold(
      extendBodyBehindAppBar: true, extendBody: true,
      appBar: AdpBar(large: true, leading: const CloseTo(path: '/adp'), title: Text(it.title)),
      bottomNavigationBar: BottomAction(child: FilledButton(onPressed: () => context.push(Uri(path: '/contact', queryParameters: {'topic': it.topic, if (_chosen.isNotEmpty) 'about': [for (final choice in it.choices) if (_chosen.contains(choice)) choice].join(', ')}).toString()), child: Text(it.ask))),
      body: PageList(children: [
        SizedBox(height: 150, child: ClipRRect(borderRadius: Corner.leaf, child: CustomPaint(painter: AdpMark(ground: context.c.deep, from: context.c.lime, to: const Color(0xFF1C8A90), center: const Alignment(.75, .2), size: 1.9), child: Align(alignment: Alignment.bottomLeft, child: Padding(padding: const EdgeInsets.all(Gap.xl), child: Icon(it.icon, size: 44, color: Colors.white)))))),
        const SizedBox(height: Gap.xl),
        Semantics(header: true, child: Text(it.title, style: context.t.displaySmall)),
        const SizedBox(height: Gap.m),
        Text(it.intro, style: context.t.bodyLarge!.copyWith(color: context.c.muted)),
        if (it.parts.isNotEmpty) ...[
          const SizedBox(height: Gap.xl),
          for (final (index, (name, detail)) in it.parts.indexed)
            Reveal(
              index: index,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: Gap.s),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Padding(padding: const EdgeInsets.only(top: 3), child: ExcludeSemantics(child: SizedBox.square(dimension: 20, child: CustomPaint(painter: AdpMark(from: context.c.action, to: context.c.action, center: Alignment.center, size: 1))))),
                  const SizedBox(width: Gap.m),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(name, style: context.t.titleMedium), if (detail != null) Text(detail, style: context.t.bodyMedium!.copyWith(color: context.c.muted))])),
                ]),
              ),
            ),
        ],
        if (it.choose != null) ...[
          SectionTitle(it.choose!),
          Wrap(spacing: Gap.s, runSpacing: Gap.xs, children: [for (final choice in it.choices) FilterChip(label: Text(choice), selected: _chosen.contains(choice), onSelected: (on) { Haptic.tap(); setState(() => on ? _chosen.add(choice) : _chosen.remove(choice)); })]),
        ],
        if (it.note != null) ...[const SizedBox(height: Gap.xl), Note(it.note!, action: it.id == 'summit' ? 'Voir l’agenda' : null, onAction: it.id == 'summit' ? () => context.push('/events') : null)],
      ]),
    );
  }
}
