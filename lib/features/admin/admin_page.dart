import 'package:adp_mobile/core/design/glass.dart';
import 'package:adp_mobile/core/design/components.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:adp_mobile/core/format.dart';
import 'package:adp_mobile/data/adp_api.dart';
import 'package:adp_mobile/data/models.dart';
import 'package:adp_mobile/features/projects/projects_page.dart';
import 'package:adp_mobile/state/app_cubits.dart';
import 'package:adp_mobile/state/load_cubit.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'dart:convert';

/// Opens on what is waiting for a decision, most pressing first. Figures come after.
class AdminPage extends StatelessWidget {
  const AdminPage({super.key});
  @override
  Widget build(BuildContext context) => BlocBuilder<OverviewCubit, Loaded<Json>>(builder: (context, state) {
        final load = context.read<OverviewCubit>().load;
        return Scaffold(extendBodyBehindAppBar: true, appBar: const AdpBar(large: true, title: Text('Gérer')), body: PageList(onRefresh: load, children: [const PageTitle('Gérer'), LoadView(state, retry: load, builder: (data) => _Body(data, load))]));
      });
}

class _Body extends StatelessWidget {
  const _Body(this.data, this.reload);
  final Json data;
  final Future<void> Function() reload;

  Future<void> _export(BuildContext context, String kind) => attempt(context, () async {
        final box = context.findRenderObject() as RenderBox?;
        final origin = box == null ? null : box.localToGlobal(Offset.zero) & const Size(1, 1);
        final csv = await context.read<AdpApi>().exportCsv(kind);
        // The mark at the start tells Excel that the accents are UTF-8.
        final text = csv.startsWith('\uFEFF') ? csv : '\uFEFF$csv';
        await Share.shareXFiles([XFile.fromData(Uint8List.fromList(utf8.encode(text)), mimeType: 'text/csv', name: 'adp-$kind.csv')], fileNameOverrides: ['adp-$kind.csv'], sharePositionOrigin: origin);
      });

  static String? _online(int? count) => count == null ? null : count == 0 ? 'Rien en ligne pour l’instant' : '$count en ligne';

  @override
  Widget build(BuildContext context) {
    Future<void> open(String path) async {
      await context.push(path);
      await reload();
    }

    int count(String key) => data[key] as int? ?? 0;
    final waiting = [
      (count('membershipsToReview'), 'adhésion à valider', 'adhésions à valider', Icons.how_to_reg_outlined, '/admin/memberships'),
      (count('contentToReview'), 'texte à relire', 'textes à relire', Icons.rate_review_outlined, '/studio?status=pending'),
      (count('reports'), 'signalement', 'signalements', Icons.flag_outlined, '/admin/reports'),
      (count('messages'), 'message sans réponse', 'messages sans réponse', Icons.mail_outline_rounded, '/admin/messages'),
    ].where((item) => item.$1 > 0).toList();
    final features = data['features'] as Json;
    final off = [
      if (features['payments'] != true) 'Paiements HelloAsso', if (features['google'] != true) 'Connexion Google', if (features['apple'] != true) 'Connexion Apple', if (features['email'] != true) 'Envoi d’e-mails', if (features['push'] != true) 'Notifications sur téléphone',
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (waiting.isEmpty)
        const Note('Aucune adhésion, aucun texte ni message n’attend de réponse.', title: 'Tout est à jour', tone: Tone.good)
      else
        Group(children: [for (final (number, one, many, icon, path) in waiting) ActionRow(plural(number, one, many), icon: icon, onTap: () => open(path))]),
      if (count('paymentAlerts') > 0) ...[
        const SizedBox(height: Gap.l),
        Note('${plural(count('paymentAlerts'), 'message')} de HelloAsso à vérifier.', tone: Tone.warn),
      ],
      SectionTitle('Publier', action: 'Tout le contenu', onAction: () => open('/studio')),
      Group(children: [
        ActionRow('Écrire une actualité', detail: _online(context.watch<NewsCubit>().state.data?.length), icon: Icons.article_outlined, onTap: () => writeNew(context, 'news').then((_) => reload())),
        ActionRow('Présenter un projet', detail: _online(context.watch<ProjectsCubit>().state.data?.length), icon: Icons.spa_outlined, onTap: () => writeNew(context, 'projects').then((_) => reload())),
        ActionRow('Annoncer un événement', detail: _online(context.watch<EventsCubit>().state.data?.length), icon: Icons.event_outlined, onTap: () => writeNew(context, 'events').then((_) => reload())),
      ]),
      const SectionTitle('Suivre'),
      Group(children: [
        ActionRow('Adhésions', detail: count('membershipsUnpaid') == 0 ? null : '${plural(count('membershipsUnpaid'), 'demande')} en attente de cotisation', icon: Icons.card_membership_rounded, onTap: () => open('/admin/memberships')),
        ActionRow('Comptes et rôles', icon: Icons.people_outline_rounded, onTap: () => open('/admin/people')),
        ActionRow('Messages reçus', icon: Icons.inbox_outlined, onTap: () => open('/admin/messages')),
        ActionRow('Signalements', icon: Icons.flag_outlined, onTap: () => open('/admin/reports')),
      ]),
      const SectionTitle('En chiffres'),
      Group(children: [
        _Figure('Adhésions en cours', '${count('activeMembers')}'), _Figure('Comptes', '${count('accounts')}'), _Figure('Dons confirmés cette année', euros(count('donationsCents'))),
      ]),
      const SectionTitle('Trésorerie'),
      Group(children: [
        Builder(builder: (row) => ActionRow('Exporter les adhésions', detail: 'Fichier CSV, s’ouvre dans Excel', icon: Icons.download_rounded, onTap: () => _export(row, 'members'))),
        Builder(builder: (row) => ActionRow('Exporter les dons', detail: 'Fichier CSV, s’ouvre dans Excel', icon: Icons.download_rounded, onTap: () => _export(row, 'donations'))),
        if (features['payments'] == true)
          ActionRow('Vérifier les paiements en attente', detail: 'Interroge HelloAsso maintenant', icon: Icons.sync_rounded, onTap: () => attempt(context, () async { await context.read<AdpApi>().checkPayments(); await reload(); }, done: 'Paiements vérifiés')),
      ]),
      if (off.isNotEmpty) ...[const SizedBox(height: Gap.xl), Note('${off.join(', ')}.', title: 'Pas encore configuré sur le serveur', icon: Icons.settings_outlined)],
      if (features['payments'] == true && features['helloAssoEnvironment'] != 'production') const Padding(padding: EdgeInsets.only(top: Gap.l), child: Note('HelloAsso est en mode test : aucun paiement n’est réel.', tone: Tone.warn)),
    ]);
  }
}

class _Figure extends StatelessWidget {
  const _Figure(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) => MergeSemantics(child: ListTile(title: Text(label), trailing: Text(value, style: context.t.titleLarge)));
}
