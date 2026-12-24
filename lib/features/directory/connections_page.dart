import 'package:adp_mobile/core/design/glass.dart';
import 'package:adp_mobile/core/design/components.dart';
import 'package:adp_mobile/core/design/cover.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:adp_mobile/core/platform/links.dart';
import 'package:adp_mobile/data/adp_api.dart';
import 'package:adp_mobile/data/models.dart';
import 'package:adp_mobile/state/load_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

class ConnectionsPage extends StatelessWidget {
  const ConnectionsPage({super.key});
  @override
  Widget build(BuildContext context) => BlocProvider(
        create: (context) => LoadCubit<List<Connection>>.direct(context.read<AdpApi>().connections)..load(),
        child: BlocBuilder<LoadCubit<List<Connection>>, Loaded<List<Connection>>>(builder: (context, state) {
          final load = context.read<LoadCubit<List<Connection>>>().load;
          return Scaffold(
            extendBodyBehindAppBar: true, appBar: AdpBar(leading: const CloseTo(), title: const Text('Mes contacts')),
            body: PageList(onRefresh: load, children: [
              LoadView(state, retry: load, empty: Blank(title: 'Aucune demande', text: 'Les demandes envoyées et reçues dans l’annuaire se retrouvent ici.', action: 'Ouvrir l’annuaire', onAction: () => context.pushReplacement('/directory')), builder: (all) {
                final waiting = all.where((c) => c.incoming && c.status == 'pending'), known = all.where((c) => c.status == 'accepted'), sent = all.where((c) => !c.incoming && c.status == 'pending');
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (waiting.isNotEmpty) ...[
                    Text('À vous de répondre', style: context.t.headlineSmall),
                    const SizedBox(height: Gap.m),
                    Group(children: [for (final c in waiting) _Request(c, load)]),
                    const SizedBox(height: Gap.xl),
                  ],
                  if (known.isNotEmpty) ...[
                    Text('En contact', style: context.t.headlineSmall),
                    const SizedBox(height: Gap.m),
                    Group(children: [
                      for (final c in known) ListTile(leading: Initials(c.name), title: Text(c.name), subtitle: Text(c.email ?? c.country), trailing: c.email == null ? null : const Icon(Icons.mail_outline_rounded), onTap: c.email == null ? null : () => openOutside(Uri(scheme: 'mailto', path: c.email))),
                    ]),
                    const SizedBox(height: Gap.xl),
                  ],
                  if (sent.isNotEmpty) ...[
                    Text('En attente de réponse', style: context.t.headlineSmall),
                    const SizedBox(height: Gap.m),
                    Group(children: [for (final c in sent) ListTile(leading: Initials(c.name), title: Text(c.name), subtitle: Text(c.country))]),
                  ],
                  if (waiting.isEmpty && known.isEmpty && sent.isEmpty) const Blank(title: 'Rien en attente', text: 'Aucune demande en cours pour le moment.'),
                ]);
              }),
            ]),
          );
        }),
      );
}

class _Request extends StatelessWidget {
  const _Request(this.request, this.reload);
  final Connection request;
  final Future<void> Function() reload;

  Future<void> _answer(BuildContext context, bool accept) async {
    await context.read<AdpApi>().answer(request.id, accept: accept);
    if (context.mounted) say(context, accept ? 'Vous voyez maintenant vos e-mails respectifs' : 'Demande déclinée');
    await reload();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(Gap.l),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Initials(request.name), const SizedBox(width: Gap.m), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(request.name, style: context.t.titleMedium), Text('${request.country} · souhaite vous contacter', style: context.t.bodySmall)]))]),
          const SizedBox(height: Gap.m),
          Text('Si vous acceptez, vous verrez chacun l’e-mail de l’autre.', style: context.t.bodySmall),
          const SizedBox(height: Gap.m),
          Row(children: [Expanded(child: ActionButton('Décliner', quiet: true, onPressed: () => _answer(context, false))), const SizedBox(width: Gap.m), Expanded(child: ActionButton('Accepter', onPressed: () => _answer(context, true)))]),
        ]),
      );
}
