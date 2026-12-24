import 'package:adp_mobile/core/design/glass.dart';
import 'package:adp_mobile/core/design/components.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:adp_mobile/core/format.dart';
import 'package:adp_mobile/data/adp_api.dart';
import 'package:adp_mobile/data/models.dart';
import 'package:adp_mobile/state/load_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

class DonationsPage extends StatelessWidget {
  const DonationsPage({super.key});
  @override
  Widget build(BuildContext context) => BlocProvider(
        create: (context) => LoadCubit<List<Donation>>.direct(context.read<AdpApi>().donations)..load(),
        child: BlocBuilder<LoadCubit<List<Donation>>, Loaded<List<Donation>>>(builder: (context, state) {
          final load = context.read<LoadCubit<List<Donation>>>().load;
          return Scaffold(
            extendBodyBehindAppBar: true, appBar: AdpBar(leading: const CloseTo(), title: const Text('Mes dons')),
            body: PageList(onRefresh: load, children: [
              LoadView(state, retry: load, empty: Blank(title: 'Pas encore de don', text: 'Vos dons faits avec ce compte apparaîtront ici.', action: 'Faire un don', onAction: () => context.push('/donate')), builder: (donations) {
                final total = donations.where((donation) => donation.status == 'confirmed').fold(0, (sum, donation) => sum + donation.amountCents);
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (total > 0) Padding(padding: const EdgeInsets.only(bottom: Gap.xl), child: Text('${euros(total)} donnés. Merci !', style: context.t.headlineMedium)),
                  Group(children: [
                    for (final donation in donations)
                      ListTile(
                        title: Text(euros(donation.amountCents)), subtitle: Text([donation.projectTitle ?? 'Là où c’est le plus utile', recently(donation.createdAt)].join(' · ')),
                        trailing: switch (donation.status) { 'confirmed' => const Tag('Confirmé', tone: Tone.good), 'pending' => const Tag('En attente', tone: Tone.warn), _ => const Tag('Annulé') },
                      ),
                  ]),
                  const SizedBox(height: Gap.l),
                  Text('Les dons mensuels et les reçus se retrouvent dans votre espace HelloAsso.', style: context.t.bodySmall),
                ]);
              }),
            ]),
          );
        }),
      );
}
