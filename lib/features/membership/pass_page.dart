import 'package:adp_mobile/core/design/glass.dart';
import 'package:adp_mobile/core/design/components.dart';
import 'package:adp_mobile/core/design/cover.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:adp_mobile/core/format.dart';
import 'package:adp_mobile/data/models.dart';
import 'package:adp_mobile/state/app_cubits.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

class PassPage extends StatelessWidget {
  const PassPage({super.key});
  @override
  Widget build(BuildContext context) {
    final user = context.watch<SessionCubit>().state.user;
    final state = context.watch<MemberCubit>().state;
    final pass = state.pass;
    return Scaffold(
      extendBodyBehindAppBar: true, appBar: AdpBar(large: true, title: const Text('e-Pass')),
      body: PageList(onRefresh: user == null ? null : context.read<MemberCubit>().load, children: [
        const PageTitle('e-Pass'),
        if (user == null)
          Blank(title: 'Votre carte d’adhérent', text: 'L’e-Pass prouve votre adhésion aux événements de l’association. Connectez-vous pour le retrouver.', action: 'Se connecter', onAction: () => context.push('/login?from=/pass'))
        else if (pass != null && !pass.expired) ...[
          Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 400), child: PassCard(pass, name: user.name))),
          const SizedBox(height: Gap.l),
          if (state.error?.offline ?? false) const Note('Hors connexion : votre e-Pass fonctionne quand même.', icon: Icons.cloud_off_rounded) else Text('Présentez ce code à l’entrée. Il s’ouvre aussi sans réseau.', style: context.t.bodySmall, textAlign: TextAlign.center),
          const SizedBox(height: Gap.l),
          TextButton(onPressed: () => context.push('/membership'), child: const Text('Voir mon adhésion')),
        ] else if (!state.known)
          state.error == null ? const Skeleton(height: 420, count: 1) : Blank(title: 'Chargement impossible', text: state.error!.message, action: 'Réessayer', onAction: context.read<MemberCubit>().load)
        else
          switch (state.membership) {
            null => Blank(title: 'Pas encore d’e-Pass', text: 'Il apparaît ici dès que le bureau a validé votre adhésion.', action: 'Demander mon adhésion', onAction: () => context.push('/membership')),
            Membership(status: 'submitted' || 'paymentConfirmed' || 'pendingReview') => Blank(title: 'Bientôt là', text: 'Votre demande d’adhésion est en cours. L’e-Pass s’ouvrira à la validation.', action: 'Suivre ma demande', onAction: () => context.push('/membership')),
            _ => Blank(title: 'Votre e-Pass n’est plus valable', text: 'Renouvelez votre adhésion pour en recevoir un nouveau.', action: 'Voir mon adhésion', onAction: () => context.push('/membership')),
          },
      ]),
    );
  }
}

/// The signature object of the app: the logo's gradient, its shape, and a code that any phone camera can read.
class PassCard extends StatelessWidget {
  const PassCard(this.pass, {super.key, required this.name});
  final EPass pass;
  final String name;
  @override
  Widget build(BuildContext context) {
    final config = context.watch<ConfigCubit>().state;
    final code = config.webUrl == null ? pass.qrPayload : '${config.webUrl}/verify/${pass.qrPayload}';
    const shape = BorderRadius.only(topLeft: Radius.circular(Corner.medium), topRight: Radius.circular(56), bottomLeft: Radius.circular(56), bottomRight: Radius.circular(Corner.medium));
    Widget line(String label, String value) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(label, style: context.t.bodySmall!.copyWith(color: const Color(0xFFD6E8E6))), Text(value, style: context.t.titleMedium!.copyWith(color: Colors.white))]);
    return Semantics(
      container: true, label: 'e-Pass de $name, formule ${config.planName(pass.plan)}, valable jusqu’au ${longDate(pass.validUntil)}',
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: const BoxDecoration(borderRadius: shape, gradient: LinearGradient(begin: Alignment.bottomLeft, end: Alignment.topRight, colors: [Color(0xFF2B8C86), Color(0xFF0E5963), Color(0xFF0B3F48)], stops: [0, .5, 1])),
          child: ClipRRect(
            borderRadius: shape,
            child: CustomPaint(
              painter: const AdpMark(from: Color(0x66BCDC4E), to: Color(0x331C8A90), center: Alignment(1.08, -1.02), size: .72),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.xl, Gap.xl, Gap.xl),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Association Djerba Project', style: context.t.titleSmall!.copyWith(color: Colors.white)),
                  const SizedBox(height: Gap.xxl),
                  Text(name, style: context.t.headlineMedium!.copyWith(color: Colors.white)),
                  const SizedBox(height: Gap.l),
                  Wrap(spacing: Gap.xxl, runSpacing: Gap.m, children: [line('Formule', config.planName(pass.plan)), line('Valable jusqu’au', longDate(pass.validUntil))]),
                  const SizedBox(height: Gap.xl),
                  Container(
                    padding: const EdgeInsets.all(Gap.l), decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.only(topLeft: Radius.circular(Corner.small), topRight: Radius.circular(Corner.large), bottomLeft: Radius.circular(Corner.large), bottomRight: Radius.circular(Corner.small))),
                    child: AspectRatio(aspectRatio: 1, child: QrImageView(data: code, padding: EdgeInsets.zero, errorCorrectionLevel: QrErrorCorrectLevel.M, eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: Color(0xFF0A2A30)), dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: Color(0xFF0A2A30)))),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
