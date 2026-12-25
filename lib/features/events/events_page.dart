import 'package:adp_mobile/core/design/glass.dart';
import 'package:adp_mobile/app/router.dart';
import 'package:adp_mobile/core/design/components.dart';
import 'package:adp_mobile/core/design/cover.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:adp_mobile/core/format.dart';
import 'package:adp_mobile/core/platform/links.dart';
import 'package:adp_mobile/data/adp_api.dart';
import 'package:adp_mobile/data/models.dart';
import 'package:adp_mobile/features/news/news_page.dart';
import 'package:adp_mobile/features/news/share.dart';
import 'package:adp_mobile/features/projects/projects_page.dart';
import 'package:adp_mobile/state/app_cubits.dart';
import 'package:adp_mobile/state/load_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

class EventsPage extends StatelessWidget {
  const EventsPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        extendBodyBehindAppBar: true, appBar: AdpBar(leading: const CloseTo(), title: const Text('Agenda')),
        body: PageList(onRefresh: context.read<EventsCubit>().load, children: const [Agenda()]),
      );
}

/// Coming dates, then the past ones. Also shown in the « Actualités » tab.
class Agenda extends StatelessWidget {
  const Agenda({super.key});
  @override
  Widget build(BuildContext context) => BlocBuilder<EventsCubit, Loaded<List<AdpEvent>>>(
        builder: (context, state) => LoadView(state, retry: context.read<EventsCubit>().load, empty: const NothingYet(title: 'Aucun rendez-vous annoncé', text: 'Les prochaines rencontres de l’association apparaîtront ici.', create: 'Annoncer un événement', type: 'events'), builder: (events) {
                final next = events.where((event) => !event.past).toList(), past = events.where((event) => event.past).toList().reversed.toList();
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (next.isEmpty) const Note('Aucun rendez-vous à venir pour le moment.') else Group(children: [for (final event in next) EventRow(event)]),
                  if (past.isNotEmpty) ...[const SectionTitle('Déjà passés'), Group(children: [for (final event in past) EventRow(event)])],
                ]);
              }),
      );
}

class EventRow extends StatelessWidget {
  const EventRow(this.event, {super.key});
  final AdpEvent event;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () => context.push('/events/${event.id}'),
        child: Padding(
          padding: const EdgeInsets.all(Gap.l),
          child: Row(children: [
            Semantics(
              label: longDate(event.startsAt), excludeSemantics: true,
              child: SizedBox(width: 52, child: Column(children: [Text('${event.startsAt.toLocal().day}', style: context.t.headlineMedium!.copyWith(color: event.past ? context.c.muted : context.c.action, height: 1)), Text(monthOf(event.startsAt), style: context.t.bodySmall)])),
            ),
            const SizedBox(width: Gap.l),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(event.title, style: context.t.titleMedium), const SizedBox(height: 2), Text('${hour(event.startsAt)} · ${event.location}', style: context.t.bodySmall)])),
            if (event.isRegistered) const Padding(padding: EdgeInsets.only(left: Gap.s), child: Tag('Réservé', tone: Tone.good)),
          ]),
        ),
      );
}

class EventPage extends StatelessWidget {
  const EventPage(this.id, {super.key});
  final String id;

  String _when(AdpEvent event) {
    final end = event.endsAt;
    final start = '${longDate(event.startsAt)}, ${hour(event.startsAt)}';
    if (end == null) return start;
    return DateUtils.isSameDay(event.startsAt.toLocal(), end.toLocal()) ? '$start à ${hour(end)}' : 'Du $start au ${longDate(end)}, ${hour(end)}';
  }

  /// Google Calendar opens in the browser or its app, on both kinds of phone.
  Uri _calendar(AdpEvent event) {
    String stamp(DateTime date) => date.toUtc().toIso8601String().replaceAll(RegExp(r'[-:]|\.\d+'), '');
    return Uri.https('calendar.google.com', '/calendar/render', {'action': 'TEMPLATE', 'text': event.title, 'details': event.summary, 'location': event.location, 'dates': '${stamp(event.startsAt)}/${stamp(event.endsAt ?? event.startsAt.add(const Duration(hours: 2)))}'});
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.watch<EventsCubit>();
    final event = cubit.state.data?.where((event) => event.id == id).firstOrNull;
    if (event == null) return ContentMissing(state: cubit.state, retry: cubit.load);
    final open = event.registrationOpen && !event.past;
    Future<void> register(bool join) async {
      if (!context.read<SessionCubit>().state.signedIn) return context.push<void>(signInFor('/events/$id'));
      await context.read<AdpApi>().setRegistration(id, join: join);
      await cubit.load();
      if (context.mounted) say(context, join ? 'Inscription confirmée. À bientôt !' : 'Votre inscription est annulée.');
    }

    return Scaffold(
      extendBodyBehindAppBar: true, appBar: AdpBar(leading: const CloseTo(), actions: [ShareButton(event)]),
      extendBody: true, bottomNavigationBar: open ? BottomAction(child: event.isRegistered ? ActionButton('Annuler mon inscription', key: const ValueKey('leave'), quiet: true, onPressed: () => register(false)) : ActionButton('M’inscrire', key: const ValueKey('join'), onPressed: () => register(true))) : null,
      body: PageList(children: [
        Cover(url: event.cover, seed: event.title),
        const SizedBox(height: Gap.xl),
        Semantics(header: true, child: Text(event.title, style: context.t.displaySmall)),
        const SizedBox(height: Gap.l),
        Group(children: [
          ActionRow(_when(event), detail: event.past ? 'Cet événement est passé' : 'Ajouter à mon agenda', icon: Icons.event_outlined, onTap: event.past ? null : () => openOutside(_calendar(event))),
          ActionRow(event.location, detail: 'Voir sur la carte', icon: Icons.place_outlined, onTap: () => openOutside(Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': event.location}))),
          if (event.registrations > 0) ActionRow(plural(event.registrations, 'personne inscrite', 'personnes inscrites'), icon: Icons.people_outline_rounded),
        ]),
        if (event.isRegistered && !event.past) const Padding(padding: EdgeInsets.only(top: Gap.l), child: Note('Votre place est réservée.', tone: Tone.good)),
        const SizedBox(height: Gap.xl),
        Text(event.summary, style: context.t.bodyLarge),
        if (event.body?.isNotEmpty ?? false) ...[const SizedBox(height: Gap.l), Prose(event.body!)],
      ]),
    );
  }
}
