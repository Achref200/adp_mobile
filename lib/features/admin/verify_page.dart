import 'package:adp_mobile/core/design/glass.dart';
import 'package:adp_mobile/core/design/components.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:adp_mobile/core/format.dart';
import 'package:adp_mobile/data/adp_api.dart';
import 'package:adp_mobile/data/models.dart';
import 'package:adp_mobile/state/app_cubits.dart';
import 'package:adp_mobile/state/load_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Opens when someone from the team scans an e-Pass with the phone's camera. Readable at arm's length.
class VerifyPage extends StatelessWidget {
  const VerifyPage(this.payload, {super.key});
  final String payload;
  @override
  Widget build(BuildContext context) => BlocProvider(
        create: (context) => LoadCubit<Json>.direct(() => context.read<AdpApi>().verifyPass(payload))..load(),
        child: BlocBuilder<LoadCubit<Json>, Loaded<Json>>(builder: (context, state) {
          final Widget body;
          final error = state.error;
          if (error != null && !error.offline && (error.status ?? 500) < 500) {
            body = _Answer(good: false, title: 'e-Pass non valable', lines: [error.message]);
          } else {
            body = LoadView(state, retry: context.read<LoadCubit<Json>>().load, builder: (pass) => _Answer(
                  good: pass['valid'] == true, title: pass['valid'] == true ? 'Adhésion valable' : 'Adhésion terminée',
                  lines: [pass['holder'], context.read<ConfigCubit>().state.planName(pass['plan']), 'Jusqu’au ${longDate(DateTime.parse(pass['validUntil']))}'],
                ));
          }
          return Scaffold(extendBodyBehindAppBar: true, appBar: AdpBar(leading: const CloseTo(), title: const Text('Vérification')), body: PageList(children: [body]));
        }),
      );
}

class _Answer extends StatelessWidget {
  const _Answer({required this.good, required this.title, required this.lines});
  final bool good;
  final String title;
  final List<String> lines;
  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        child: Container(
          padding: const EdgeInsets.all(Gap.xl), decoration: BoxDecoration(color: good ? context.c.tint : context.c.dangerTint, borderRadius: Corner.leaf),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(good ? Icons.check_circle_rounded : Icons.cancel_rounded, size: 72, color: good ? context.c.action : context.c.danger),
            const SizedBox(height: Gap.xl),
            Text(title, style: context.t.displaySmall),
            const SizedBox(height: Gap.m),
            for (final (index, line) in lines.indexed) Text(line, style: index == 0 && good ? context.t.headlineSmall : context.t.bodyLarge),
          ]),
        ),
      );
}
