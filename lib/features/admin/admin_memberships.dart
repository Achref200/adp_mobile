import 'package:adp_mobile/core/design/glass.dart';
import 'package:adp_mobile/core/design/components.dart';
import 'package:adp_mobile/core/design/cover.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:adp_mobile/core/format.dart';
import 'package:adp_mobile/data/adp_api.dart';
import 'package:adp_mobile/data/models.dart';
import 'package:adp_mobile/features/projects/projects_page.dart';
import 'package:adp_mobile/state/app_cubits.dart';
import 'package:adp_mobile/state/load_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class AdminMembershipsPage extends StatefulWidget {
  const AdminMembershipsPage({super.key});
  @override
  State<AdminMembershipsPage> createState() => _AdminMembershipsPageState();
}

class _AdminMembershipsPageState extends State<AdminMembershipsPage> {
  static const _filters = {'review': 'À valider', 'unpaid': 'À régler', 'active': 'En cours', 'rejected': 'Refusées'};
  String _filter = 'review';
  late final _list = LoadCubit<List<Json>>.direct(() => context.read<AdpApi>().adminMemberships(_filter))..load();

  @override
  void dispose() {
    _list.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        extendBodyBehindAppBar: true, appBar: AdpBar(leading: const CloseTo(), title: const Text('Adhésions')),
        body: PageList(onRefresh: _list.load, children: [
          FilterRow(all: null, options: _filters, value: _filter, onChanged: (value) { setState(() => _filter = value ?? _filter); _list.load(); }),
          BlocBuilder<LoadCubit<List<Json>>, Loaded<List<Json>>>(
            bloc: _list,
            // While the filter changes, the old list would show the wrong buttons.
            builder: (context, state) => state.busy ? const Skeleton() : LoadView(state, retry: _list.load, empty: Blank(title: 'Rien ici', text: _filter == 'review' ? 'Aucune demande n’attend l’avis du bureau.' : 'Aucune adhésion dans cette liste.'), builder: (items) => Group(children: [for (final item in items) _tile(item)])),
          ),
        ]),
      );

  Widget _tile(Json item) => ListTile(
        onTap: () => _open(item), leading: Initials(item['name']), title: Text(item['name']),
        subtitle: Text([context.read<ConfigCubit>().state.planName(item['plan']), euros(item['amountCents']), if (_filter == 'active' && item['expiresAt'] != null) 'jusqu’au ${longDate(DateTime.parse(item['expiresAt']))}' else if (item['submittedAt'] != null) recently(DateTime.parse(item['submittedAt']))].join(' · ')),
        trailing: Icon(Icons.chevron_right_rounded, color: context.c.muted),
      );

  Future<void> _open(Json item) async {
    final api = context.read<AdpApi>();
    final name = item['name'] as String;
    final paid = item['paidAt'] != null;
    final outcome = await openSheet<String>(context, title: name, builder: (sheet) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Group(children: [
            ActionRow(context.read<ConfigCubit>().state.planName(item['plan']), detail: euros(item['amountCents']), icon: Icons.card_membership_rounded),
            ActionRow(paid ? 'Cotisation reçue' : 'Cotisation non reçue', detail: paid ? longDate(DateTime.parse(item['paidAt'])) : null, icon: paid ? Icons.check_circle_outline_rounded : Icons.schedule_rounded),
            ActionRow(item['email'], detail: item['country'], icon: Icons.person_outline_rounded),
            if (item['referrerName'] != null) ActionRow('Invitation de ${item['referrerName']}', icon: Icons.person_add_alt_1_outlined),
          ]),
          const SizedBox(height: Gap.xl),
          Text('Lien avec Djerba', style: sheet.t.titleSmall),
          SelectableText(item['djerbaConnection'] ?? 'Non précisé', style: sheet.t.bodyMedium),
          if ((item['motivation'] as String?)?.isNotEmpty ?? false) ...[const SizedBox(height: Gap.l), Text('Ce que cette personne veut apporter', style: sheet.t.titleSmall), SelectableText(item['motivation'], style: sheet.t.bodyMedium)],
          if (item['rejectionReason'] != null) ...[const SizedBox(height: Gap.l), Note(item['rejectionReason'], title: 'Raison du refus', tone: Tone.bad)],
          const SizedBox(height: Gap.xl),
          if (_filter == 'review') ...[
            ActionButton('Valider l’adhésion', onPressed: () async { await api.approve(item['id'], paidOffline: false); if (sheet.mounted) Navigator.pop(sheet, 'approved'); }),
            const SizedBox(height: Gap.m),
          ],
          if (_filter == 'unpaid') ...[
            ActionButton('Cotisation reçue autrement, valider', onPressed: () async {
              if (!await confirm(sheet, title: 'Cotisation bien reçue ?', text: 'Confirmez que ${euros(item['amountCents'])} ont été reçus par chèque, espèces ou virement. L’adhésion sera validée.', action: 'Oui, valider')) return;
              await api.approve(item['id'], paidOffline: true);
              if (sheet.mounted) Navigator.pop(sheet, 'approved');
            }),
            const SizedBox(height: Gap.m),
          ],
          if (_filter == 'review' || _filter == 'unpaid') ActionButton('Refuser…', quiet: true, danger: true, onPressed: () async => Navigator.pop(sheet, 'refuse')),
        ]));
    if (!mounted || outcome == null) return;
    if (outcome == 'approved') say(context, 'Adhésion de $name validée');
    if (outcome == 'refuse') {
      final reason = await askText(context, title: 'Refuser la demande', label: 'Raison', action: 'Refuser la demande', danger: true, helper: 'La personne lira ce texte et pourra renvoyer une demande.');
      if (reason == null || !mounted) return;
      var refund = false;
      if (!await attempt(context, () async => refund = await api.refuse(item['id'], reason)) || !mounted) return;
      if (refund) {
        await showDialog<void>(context: context, builder: (dialog) => AlertDialog(title: const Text('Cotisation à rembourser'), content: Text('$name avait réglé ${euros(item['amountCents'])}. Le remboursement se fait depuis l’espace HelloAsso de l’association.'), actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Compris'))]));
      } else {
        say(context, 'Demande refusée');
      }
    }
    await _list.load();
  }
}
