import 'package:adp_mobile/core/design/glass.dart';
import 'dart:async';
import 'package:adp_mobile/core/design/components.dart';
import 'package:adp_mobile/core/design/motion.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:adp_mobile/core/format.dart';
import 'package:adp_mobile/core/platform/links.dart';
import 'package:adp_mobile/core/storage/cache.dart';
import 'package:adp_mobile/data/adp_api.dart';
import 'package:adp_mobile/data/models.dart';
import 'package:adp_mobile/state/app_cubits.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

/// The whole journey on one page: the request, the dues, the bureau's answer.
class MembershipPage extends StatefulWidget {
  const MembershipPage({super.key});
  @override
  State<MembershipPage> createState() => _MembershipPageState();
}

class _MembershipPageState extends State<MembershipPage> {
  bool _again = false;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<MemberCubit>().state;
    final membership = state.membership;
    final cubit = context.read<MemberCubit>();
    final Widget body;
    if (!state.known) {
      body = state.error == null ? const Skeleton(height: 120, count: 3) : Blank(title: 'Chargement impossible', text: state.error!.message, action: 'Réessayer', onAction: cubit.load);
    } else if (membership == null || _again) {
      body = _Request(renewal: membership?.active ?? false, onSent: () => setState(() => _again = false));
    } else {
      body = _Follow(membership, onAgain: () => setState(() => _again = true));
    }
    return Scaffold(extendBodyBehindAppBar: true, appBar: AdpBar(leading: const CloseTo(), title: const Text('Adhésion')), body: PageList(onRefresh: cubit.load, children: [body]));
  }
}

class _Request extends StatefulWidget {
  const _Request({required this.renewal, required this.onSent});
  final bool renewal;
  final VoidCallback onSent;
  @override
  State<_Request> createState() => _RequestState();
}

class _RequestState extends State<_Request> {
  final _form = GlobalKey<FormState>(), _link = TextEditingController(), _why = TextEditingController();
  String? _plan;

  /// Written as the person types: a call or a lost network does not erase it.
  @override
  void initState() {
    super.initState();
    Cache.read('membership_draft').then((draft) {
      if (!mounted || draft is! Map) return;
      setState(() => _plan = draft['plan'] as String?);
      _link.text = '${draft['link'] ?? ''}';
      _why.text = '${draft['why'] ?? ''}';
    });
  }

  void _keep() => Cache.write('membership_draft', {'plan': _plan, 'link': _link.text, 'why': _why.text});

  @override
  void dispose() {
    _link.dispose();
    _why.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_plan == null) return say(context, 'Choisissez une formule.', isError: true);
    if (!_form.currentState!.validate()) return;
    final api = context.read<AdpApi>(), member = context.read<MemberCubit>();
    await api.apply({'plan': _plan, 'djerbaConnection': _link.text.trim(), if (_why.text.trim().isNotEmpty) 'motivation': _why.text.trim()});
    await Cache.write('membership_draft', null);
    await member.load();
    widget.onSent();
  }

  @override
  Widget build(BuildContext context) {
    final config = context.watch<ConfigCubit>();
    return Form(
      key: _form,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(header: true, child: Text(widget.renewal ? 'Une année de plus' : 'Demander votre adhésion', style: context.t.displaySmall)),
        const SizedBox(height: Gap.s),
        Text('Vous choisissez votre formule, vous réglez la cotisation, puis le bureau valide votre demande.', style: context.t.bodyMedium!.copyWith(color: context.c.muted)),
        const SectionTitle('Votre formule'),
        if (config.state.plans.isEmpty)
          Note('Les formules n’ont pas pu être chargées.', tone: Tone.warn, action: 'Réessayer', onAction: config.load)
        else
          RadioGroup<String>(
            groupValue: _plan, onChanged: (value) { Haptic.tap(); setState(() => _plan = value); _keep(); },
            child: Group(children: [
              for (final plan in config.state.plans)
                RadioListTile<String>(
                  value: plan.id, selected: _plan == plan.id, selectedTileColor: context.c.tint, controlAffinity: ListTileControlAffinity.leading, title: Text(plan.name), subtitle: Text(plan.description),
                  secondary: Text('${euros(plan.amountCents)}\npar an', textAlign: TextAlign.right, style: context.t.titleSmall),
                ),
            ]),
          ),
        const SectionTitle('Vous et Djerba'),
        Field('Votre lien avec l’île', controller: _link, lines: 2, capitalize: TextCapitalization.sentences, hint: 'Famille à Midoun, ancien élève, amoureux de l’île…', onChanged: (_) => _keep(), validator: need(2, 'Quelques mots suffisent.')),
        Field('Ce que vous aimeriez apporter (facultatif)', controller: _why, lines: 3, capitalize: TextCapitalization.sentences, onChanged: (_) => _keep()),
        const SizedBox(height: Gap.s),
        ActionButton('Envoyer ma demande', onPressed: _send),
        const SizedBox(height: Gap.m),
        Text('Votre texte est gardé sur ce téléphone jusqu’à l’envoi.', style: context.t.bodySmall, textAlign: TextAlign.center),
      ]),
    );
  }
}

class _Follow extends StatelessWidget {
  const _Follow(this.membership, {required this.onAgain});
  final Membership membership;
  final VoidCallback onAgain;

  Future<void> _pay(BuildContext context) async {
    final checkout = await context.read<AdpApi>().payMembership(membership.id);
    await Cache.write('pending_payment', checkout.ref);
    final opened = await openPayment(checkout.url);
    if (!opened && context.mounted) say(context, 'La page de paiement n’a pas pu s’ouvrir.', isError: true);
  }

  Future<void> _withdraw(BuildContext context) async {
    if (!await confirm(context, title: 'Annuler la demande ?', text: 'Vous pourrez en envoyer une autre quand vous voudrez.', action: 'Annuler la demande', danger: true) || !context.mounted) return;
    final member = context.read<MemberCubit>();
    await context.read<AdpApi>().withdraw(membership.id);
    await member.load();
  }

  @override
  Widget build(BuildContext context) {
    final m = membership;
    final config = context.watch<ConfigCubit>().state;
    final plan = config.planName(m.plan);
    if (m.status == 'expired') return Blank(title: 'Votre adhésion est terminée', text: m.expiresAt == null ? 'Rejoignez-nous pour une nouvelle année.' : 'Elle s’est terminée le ${longDate(m.expiresAt!)}.', action: 'Renouveler', onAction: onAgain);
    final paid = m.paidAt != null, active = m.active, refused = m.status == 'rejected';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Semantics(header: true, child: Text(active ? 'Merci d’être là' : refused ? 'Demande non acceptée' : paid ? 'Le bureau examine votre demande' : 'Plus qu’une étape', style: context.t.displaySmall)),
      const SizedBox(height: Gap.s),
      Text('Formule $plan · ${euros(m.amountCents)} par an', style: context.t.bodyMedium!.copyWith(color: context.c.muted)),
      const SizedBox(height: Gap.xl),
      if (refused) ...[
        Note(m.rejectionReason ?? 'Le bureau n’a pas précisé de raison.', title: 'Réponse du bureau', tone: Tone.bad),
        if (paid) const Padding(padding: EdgeInsets.only(top: Gap.m), child: Note('Votre cotisation avait été réglée : l’équipe vous contacte pour le remboursement.')),
        const SizedBox(height: Gap.xl),
        ActionButton('Corriger et renvoyer', onPressed: () async => onAgain()),
        const SizedBox(height: Gap.m),
        ActionButton('Écrire à l’équipe', quiet: true, onPressed: () async => unawaited(context.push('/contact?topic=account'))),
      ] else ...[
        Group(children: [
          _Stage('Demande envoyée', m.submittedAt == null ? null : longDate(m.submittedAt!), done: true),
          _Stage('Cotisation reçue', paid ? longDate(m.paidAt!) : 'À régler', done: paid, current: !paid),
          _Stage('Validation par le bureau', active ? (m.reviewedAt == null ? null : longDate(m.reviewedAt!)) : 'Vous recevrez une notification', done: active, current: paid && !active),
          _Stage('e-Pass disponible', active && m.expiresAt != null ? 'Valable jusqu’au ${longDate(m.expiresAt!)}' : null, done: active),
        ]),
        const SizedBox(height: Gap.xl),
        if (!paid && !active) ...[
          if (config.payments) ...[
            ActionButton('Régler ${euros(m.amountCents)}', icon: Icons.lock_outline_rounded, onPressed: () => _pay(context)),
            const SizedBox(height: Gap.m),
            Text('Paiement sur la page sécurisée de HelloAsso. ADP ne voit jamais votre carte.', style: context.t.bodySmall, textAlign: TextAlign.center),
          ] else
            Note('Le paiement en ligne n’est pas encore ouvert. Votre demande est bien enregistrée : le bureau vous indiquera comment régler.', tone: Tone.warn, action: 'Écrire à l’équipe', onAction: () => context.push('/contact?topic=account')),
          const SizedBox(height: Gap.s),
          TextButton(onPressed: () => _withdraw(context), style: TextButton.styleFrom(foregroundColor: context.c.muted), child: const Text('Annuler ma demande')),
        ],
        if (active) ActionButton('Ouvrir mon e-Pass', onPressed: () async => context.go('/pass')),
        if (m.renewable) ...[const SizedBox(height: Gap.m), ActionButton('Renouveler pour un an', quiet: true, onPressed: () async => onAgain())],
      ],
    ]);
  }
}

class _Stage extends StatelessWidget {
  const _Stage(this.title, this.detail, {required this.done, this.current = false});
  final String title;
  final String? detail;
  final bool done, current;
  @override
  Widget build(BuildContext context) => Semantics(
        label: '$title, ${done ? 'fait' : current ? 'en cours' : 'à venir'}${detail == null ? '' : ', $detail'}', excludeSemantics: true,
        child: ListTile(
          leading: Icon(done ? Icons.check_circle_rounded : current ? Icons.radio_button_checked_rounded : Icons.circle_outlined, color: done || current ? context.c.action : context.c.line),
          title: Text(title, style: context.t.titleMedium!.copyWith(color: done || current ? null : context.c.muted)), subtitle: detail == null ? null : Text(detail!),
        ),
      );
}
