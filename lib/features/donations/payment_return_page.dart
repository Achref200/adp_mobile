import 'package:adp_mobile/core/design/glass.dart';
import 'dart:async';
import 'package:adp_mobile/core/design/components.dart';
import 'package:adp_mobile/core/design/motion.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:adp_mobile/core/format.dart';
import 'package:adp_mobile/core/network/api_client.dart';
import 'package:adp_mobile/core/storage/cache.dart';
import 'package:adp_mobile/data/adp_api.dart';
import 'package:adp_mobile/data/models.dart';
import 'package:adp_mobile/state/app_cubits.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

/// Back from HelloAsso. Says "confirmed" only when HelloAsso has said it to our server.
class PaymentReturnPage extends StatefulWidget {
  const PaymentReturnPage({super.key, this.reference, this.result});
  final String? reference, result;
  @override
  State<PaymentReturnPage> createState() => _PaymentReturnPageState();
}

class _PaymentReturnPageState extends State<PaymentReturnPage> {
  /// Seconds before each new question: HelloAsso usually answers within a few.
  static const _waits = [0, 2, 3, 5, 8, 12];
  PaymentState? _payment;
  ApiException? _error;
  bool _asking = true;

  @override
  void initState() {
    super.initState();
    _ask();
  }

  Future<void> _ask() async {
    final api = context.read<AdpApi>();
    final reference = widget.reference ?? await Cache.read('pending_payment') as String?;
    if (reference == null) return context.mounted ? setState(() => _asking = false) : null;
    if (mounted) setState(() => _asking = true);
    // After "cancelled" one look is enough.
    for (final wait in widget.result == 'success' || widget.result == null ? _waits : _waits.take(1)) {
      await Future<void>.delayed(Duration(seconds: wait));
      if (!mounted) return;
      try {
        final payment = await api.payment(reference);
        if (!mounted) return;
        setState(() { _payment = payment; _error = null; });
        if (payment.status != 'pending') break;
      } on ApiException catch (error) {
        if (!mounted) return;
        setState(() => _error = error);
      }
    }
    if (!mounted) return;
    setState(() => _asking = false);
    if (_payment?.status != 'confirmed') return;
    Haptic.success();
    unawaited(Cache.write('pending_payment', null));
    unawaited(context.read<ProjectsCubit>().load());
    if (context.read<SessionCubit>().state.signedIn) unawaited(context.read<MemberCubit>().load());
  }

  @override
  Widget build(BuildContext context) {
    final payment = _payment;
    final membership = payment?.kind == 'membership';
    final cancelled = widget.result == 'cancelled' || widget.result == 'error' || payment?.status == 'cancelled';
    final Widget body;
    if (payment?.status == 'confirmed') {
      body = _Result(
        icon: Icons.check_rounded, good: true, title: 'Merci !',
        text: membership ? 'Votre cotisation de ${euros(payment!.amountCents)} est confirmée. Le bureau examine maintenant votre demande.' : 'Votre don de ${euros(payment!.amountCents)}${payment.projectTitle == null ? '' : ' pour « ${payment.projectTitle} »'} est confirmé. HelloAsso vous envoie la confirmation par e-mail.',
        actions: [ActionButton(membership ? 'Suivre mon adhésion' : 'Voir les projets', onPressed: () async => context.go(membership ? '/membership' : '/projects'))],
      );
    } else if (_asking && !cancelled) {
      body = const _Result(icon: null, title: 'Nous vérifions auprès de HelloAsso', text: 'Quelques secondes suffisent en général.', actions: []);
    } else if (cancelled) {
      body = _Result(icon: Icons.close_rounded, title: widget.result == 'error' ? 'Le paiement n’a pas abouti' : 'Paiement annulé', text: 'Rien n’a été débité.', actions: [ActionButton('Réessayer', onPressed: () async => context.go(membership ? '/membership' : '/donate'))]);
    } else {
      body = _Result(
        icon: Icons.schedule_rounded, title: 'Pas encore confirmé', text: _error?.message ?? 'HelloAsso n’a pas encore confirmé ce paiement. Inutile de payer une deuxième fois : nous vérifions automatiquement.',
        actions: [ActionButton('Vérifier de nouveau', onPressed: _ask), const SizedBox(height: Gap.m), ActionButton('Contacter l’équipe', quiet: true, onPressed: () async => unawaited(context.push('/contact?topic=question')))],
      );
    }
    return Scaffold(
      extendBodyBehindAppBar: true, appBar: AdpBar(actions: [IconButton(tooltip: 'Fermer', onPressed: () => context.go('/home'), icon: const Icon(Icons.close_rounded)), const SizedBox(width: Gap.s)]),
      body: PageList(children: [AnimatedSwitcher(duration: const Duration(milliseconds: 240), child: KeyedSubtree(key: ValueKey('${payment?.status}$_asking'), child: body))]),
    );
  }
}

class _Result extends StatelessWidget {
  const _Result({required this.icon, required this.title, required this.text, required this.actions, this.good = false});
  final IconData? icon;
  final String title, text;
  final List<Widget> actions;
  final bool good;
  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        child: Padding(
          padding: const EdgeInsets.only(top: 56),
          child: Column(children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: good && !context.reduceMotion ? .6 : 1, end: 1), duration: const Duration(milliseconds: 520), curve: Curves.easeOutBack,
              builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
              child: Container(width: 84, height: 84, alignment: Alignment.center, decoration: BoxDecoration(color: good ? context.c.action : context.c.sunken, borderRadius: Corner.leaf), child: icon == null ? const CircularProgressIndicator() : Icon(icon, size: 42, color: good ? context.c.onAction : context.c.ink)),
            ),
            const SizedBox(height: Gap.xl),
            Text(title, style: context.t.headlineMedium, textAlign: TextAlign.center),
            const SizedBox(height: Gap.s),
            Text(text, style: context.t.bodyMedium!.copyWith(color: context.c.muted), textAlign: TextAlign.center),
            const SizedBox(height: Gap.xl),
            ...actions,
          ]),
        ),
      );
}
