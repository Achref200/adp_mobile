import 'package:adp_mobile/core/design/glass.dart';
import 'package:adp_mobile/core/design/components.dart';
import 'package:adp_mobile/core/design/cover.dart';
import 'package:adp_mobile/core/design/motion.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:adp_mobile/core/format.dart';
import 'package:adp_mobile/data/models.dart';
import 'package:adp_mobile/features/events/events_page.dart';
import 'package:adp_mobile/features/news/news_page.dart';
import 'package:adp_mobile/features/projects/projects_page.dart';
import 'package:adp_mobile/features/services/services_page.dart';
import 'package:adp_mobile/state/app_cubits.dart';
import 'package:adp_mobile/state/load_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  Future<void> _refresh(BuildContext context) => Future.wait([
        context.read<ProjectsCubit>().load(), context.read<NewsCubit>().load(), context.read<EventsCubit>().load(), context.read<StatsCubit>().load(),
        if (context.read<SessionCubit>().state.signedIn) ...[context.read<MemberCubit>().load(), context.read<InboxCubit>().load()],
        if (context.read<SessionCubit>().state.user?.isAdmin ?? false) context.read<OverviewCubit>().load(),
      ]);

  @override
  Widget build(BuildContext context) => Scaffold(
        extendBodyBehindAppBar: true,
        appBar: const AdpBar(onDeep: true, leading: _Brand(), actions: [_Bell()]),
        body: RefreshIndicator(
            onRefresh: () => _refresh(context), color: context.c.action, edgeOffset: MediaQuery.paddingOf(context).top,
            child: LayoutBuilder(builder: (context, box) {
              final side = ((box.maxWidth - contentWidth) / 2).clamp(Gap.page, double.infinity);
              Widget inset(Widget child) => Padding(padding: EdgeInsets.symmetric(horizontal: side), child: child);
              return ListView(padding: EdgeInsets.only(bottom: Gap.xl + MediaQuery.paddingOf(context).bottom), children: [
                _Header(side: side),
                inset(const _Impact()),
                _Projects(side: side),
                inset(const _NextEvent()),
                inset(const _LatestNews()),
                inset(const _TakePart()),
              ]);
            }),
        ),
      );
}

/// The logo and the name, always in the bar.
class _Brand extends StatelessWidget {
  const _Brand();
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: Gap.m),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const ExcludeSemantics(child: SizedBox.square(dimension: 30, child: CustomPaint(painter: AdpMark(from: Color(0xFFA9CB45), to: Color(0xFF2E9A97), center: Alignment.center, size: 1)))),
          const SizedBox(width: Gap.s),
          Text('ADP', semanticsLabel: 'Association Djerba Project', style: context.t.titleMedium!.copyWith(color: IconTheme.of(context).color)),
        ]),
      );
}

class _Bell extends StatelessWidget {
  const _Bell();
  @override
  Widget build(BuildContext context) {
    if (context.watch<SessionCubit>().state.user == null) return const SizedBox.shrink();
    final unread = context.watch<InboxCubit>().state.data?.where((notice) => !notice.read).length ?? 0;
    return IconButton(
      onPressed: () => context.push('/notifications'), tooltip: unread == 0 ? 'Notifications' : plural(unread, 'notification non lue', 'notifications non lues'),
      icon: Badge(isLabelVisible: unread > 0, label: Text('$unread'), backgroundColor: context.c.lime, textColor: const Color(0xFF0B3F48), child: const Icon(Icons.notifications_none_rounded)),
    );
  }
}

/// Greeting, and the one thing that is worth doing next.
class _Header extends StatelessWidget {
  const _Header({required this.side});
  final double side;
  @override
  Widget build(BuildContext context) {
    final user = context.watch<SessionCubit>().state.user;
    return ClipRRect(
      borderRadius: const BorderRadius.only(bottomLeft: Radius.circular(Corner.large)),
      child: ColoredBox(
        color: context.c.deep,
        child: CustomPaint(
          painter: AdpMark(from: context.c.lime.withValues(alpha: .34), to: const Color(0xFF17717B), center: const Alignment(1.12, .72), size: .92),
          child: Padding(
            padding: EdgeInsets.fromLTRB(side, MediaQuery.paddingOf(context).top + Gap.xl, side, Gap.xl),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 330),
                child: Semantics(header: true, child: Text(user == null ? 'Djerba avance avec vous' : 'Bonjour ${user.firstName}', style: context.t.displaySmall!.copyWith(color: Colors.white))),
              ),
              const SizedBox(height: Gap.s),
              _NextStep(user: user),
            ]),
          ),
        ),
      ),
    );
  }
}

class _NextStep extends StatelessWidget {
  const _NextStep({required this.user});
  final User? user;
  @override
  Widget build(BuildContext context) {
    final member = context.watch<MemberCubit>().state;
    final m = member.membership;
    final isAdmin = user?.isAdmin ?? false, overview = isAdmin ? context.watch<OverviewCubit>().state.data : null, waiting = OverviewCubit.waiting(overview);
    final (text, action, path) = switch (m) {
      _ when user == null => ('Écoles, environnement, patrimoine : suivez les projets et prenez-y part, de l’île ou de loin.', 'Rejoindre l’association', '/register'),
      _ when user!.incomplete => ('Il manque votre pays pour terminer votre profil.', 'Compléter mon profil', '/me'),
      _ when isAdmin && overview == null => ('', 'Gérer l’association', '/manage'),
      _ when isAdmin && waiting == 0 => ('Tout est à jour. Donnez des nouvelles de l’association.', 'Écrire une actualité', '/studio/news/edit'),
      _ when isAdmin => ('${plural(waiting, 'demande attend', 'demandes attendent')} votre réponse.', 'Voir ce qui attend', '/manage'),
      null when !member.known => ('', null, null),
      null => ('Vous suivez l’association en sympathie. Adhérez pour recevoir votre e-Pass.', 'Demander mon adhésion', '/membership'),
      Membership(status: 'submitted') => ('Votre demande est enregistrée. Il reste la cotisation de ${euros(m.amountCents)}.', 'Finaliser mon adhésion', '/membership'),
      Membership(inReview: true) => ('Cotisation reçue, merci. Le bureau examine votre demande.', 'Suivre ma demande', '/membership'),
      Membership(status: 'rejected') => ('Votre demande n’a pas été acceptée. Vous pouvez la corriger.', 'Voir la raison', '/membership'),
      Membership(renewable: true) => ('Votre adhésion se termine le ${longDate(m.expiresAt!)}.', 'Renouveler', '/membership'),
      Membership(active: true) => ('Votre adhésion est valable jusqu’au ${longDate(m.expiresAt!)}.', 'Ouvrir mon e-Pass', '/pass'),
      _ => ('Votre adhésion est terminée. Rejoignez-nous pour une nouvelle année.', 'Renouveler', '/membership'),
    };
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 330),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(text, style: context.t.bodyMedium!.copyWith(color: const Color(0xFFD6E8E6))),
        const SizedBox(height: Gap.l),
        if (action != null)
          FilledButton(
            onPressed: () => path == '/pass' || path == '/manage' ? context.go(path!) : context.push(path!),
            style: FilledButton.styleFrom(backgroundColor: context.c.lime, foregroundColor: const Color(0xFF0A2A30)), child: Text(action),
          ),
        if (user == null) Transform.translate(offset: const Offset(-12, 6), child: TextButton(onPressed: () => context.push('/login'), style: TextButton.styleFrom(foregroundColor: Colors.white), child: const Text('J’ai déjà un compte'))),
      ]),
    );
  }
}

/// The association's figures, said as a sentence. Counted by the server, and hidden while they would say nothing.
class _Impact extends StatelessWidget {
  const _Impact();
  @override
  Widget build(BuildContext context) => BlocBuilder<StatsCubit, Loaded<Stats>>(builder: (context, state) {
        final stats = state.data;
        if (stats == null || stats.activeProjects == 0) return const SizedBox(height: Gap.s);
        final words = context.t.headlineMedium!.copyWith(color: context.c.muted, fontWeight: FontWeight.w400);
        final number = context.t.headlineMedium!.copyWith(color: context.c.action, fontWeight: FontWeight.w700);
        Iterable<Widget> phrase(int count, String text) => [RollingNumber(count, style: number), for (final word in text.split(' ')) Text(word, style: words)];
        return Padding(
          padding: const EdgeInsets.only(top: Gap.xl),
          child: MergeSemantics(
            child: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              if (stats.members > 1) ...[...phrase(stats.members, 'adhérents'), Text('font', style: words), Text('avancer', style: words)],
              ...phrase(stats.activeProjects, stats.activeProjects > 1 ? 'projets en cours' : 'projet en cours'),
              if (stats.countries > 1) ...[Text('depuis', style: words), ...phrase(stats.countries, 'pays')],
            ]),
          ),
        );
      });
}

class _Projects extends StatelessWidget {
  const _Projects({required this.side});
  final double side;
  @override
  Widget build(BuildContext context) => BlocBuilder<ProjectsCubit, Loaded<List<Project>>>(builder: (context, state) {
        Widget inset(Widget child) => Padding(padding: EdgeInsets.symmetric(horizontal: side), child: child);
        final current = (state.data ?? const <Project>[]).where((project) => project.stage != 'completed').toList();
        // What the person cares about comes first; the team's order is kept otherwise.
        final loved = {for (final id in context.watch<SessionCubit>().state.user?.interests ?? const <String>[]) interestLabels[id]};
        final shown = [...current.where((project) => loved.contains(project.category)), ...current.where((project) => !loved.contains(project.category))].take(6).toList();
        if (state.data != null && current.isEmpty) return const SizedBox.shrink();
        final width = (MediaQuery.sizeOf(context).width * .76).clamp(240.0, 330.0);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          inset(SectionTitle('Les projets', action: 'Tout voir', onAction: () => context.go('/projects'))),
          if (state.data == null)
            inset(LoadView(state, retry: context.read<ProjectsCubit>().load, skeleton: const Skeleton(height: 220, count: 1), builder: (_) => const SizedBox.shrink()))
          else
            Swipeable(
              child: SingleChildScrollView(
              scrollDirection: Axis.horizontal, padding: EdgeInsets.symmetric(horizontal: side), physics: _Snap(width + Gap.l),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final (index, project) in shown.indexed) Padding(padding: EdgeInsets.only(right: index == shown.length - 1 ? 0 : Gap.l), child: SizedBox(width: width, child: Reveal(index: index, child: ProjectCard(project)))),
              ]),
            )),
        ]);
      });
}

/// Rests on the start of a card, and keeps the speed of the finger.
class _Snap extends ScrollPhysics {
  const _Snap(this.step, {super.parent});
  final double step;
  @override
  _Snap applyTo(ScrollPhysics? ancestor) => _Snap(step, parent: buildParent(ancestor));
  @override
  Simulation? createBallisticSimulation(ScrollMetrics position, double velocity) {
    if (position.outOfRange) return super.createBallisticSimulation(position, velocity);
    final settled = super.createBallisticSimulation(position, velocity)?.x(double.infinity) ?? position.pixels;
    final target = ((settled / step).round() * step).clamp(position.minScrollExtent, position.maxScrollExtent);
    if ((target - position.pixels).abs() < toleranceFor(position).distance) return null;
    return ScrollSpringSimulation(spring, position.pixels, target, velocity, tolerance: toleranceFor(position));
  }

  @override
  bool get allowImplicitScrolling => false;
}

class _NextEvent extends StatelessWidget {
  const _NextEvent();
  @override
  Widget build(BuildContext context) => BlocBuilder<EventsCubit, Loaded<List<AdpEvent>>>(builder: (context, state) {
        final next = state.data?.where((event) => !event.past).firstOrNull;
        if (next == null) return const SizedBox.shrink();
        return Column(children: [SectionTitle('Prochain rendez-vous', action: 'Agenda', onAction: () => context.push('/events')), Reveal(child: Group(children: [EventRow(next)]))]);
      });
}

class _LatestNews extends StatelessWidget {
  const _LatestNews();
  @override
  Widget build(BuildContext context) => BlocBuilder<NewsCubit, Loaded<List<Article>>>(builder: (context, state) {
        final latest = (state.data ?? const <Article>[]).take(3).toList();
        if (latest.isEmpty) return const SizedBox.shrink();
        return Column(children: [
          SectionTitle('À la une', action: 'Tout lire', onAction: () => context.go('/news')),
          for (final (index, article) in latest.indexed) Reveal(index: index, child: Padding(padding: const EdgeInsets.only(bottom: Gap.l), child: ArticleRow(article))),
        ]);
      });
}

class _TakePart extends StatelessWidget {
  const _TakePart();
  @override
  Widget build(BuildContext context) => Column(children: [
        SectionTitle('Prendre part', action: 'Tout ce que fait ADP', onAction: () => context.push('/adp')),
        const ServiceMosaic(rows: [['donate', 'volunteering', 'investment'], ['summit'], ['awards', 'referral']]),
      ]);
}
