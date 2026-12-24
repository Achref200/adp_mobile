import 'package:adp_mobile/core/design/glass.dart';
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
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

/// One page, no account: an amount, a project if one matters, an e-mail for the confirmation.
class DonatePage extends StatefulWidget {
  const DonatePage({super.key, this.projectId});
  final String? projectId;
  @override
  State<DonatePage> createState() => _DonatePageState();
}

class _DonatePageState extends State<DonatePage> {
  static const _amounts = [10, 25, 50, 100];
  final _form = GlobalKey<FormState>(), _other = TextEditingController();
  final _email = TextEditingController();
  late String? _project = widget.projectId;
  int? _amount = 25;
  bool _monthly = false, _anonymous = false;

  @override
  void initState() {
    super.initState();
    _email.text = context.read<SessionCubit>().state.user?.email ?? '';
  }

  @override
  void dispose() {
    _other.dispose();
    _email.dispose();
    super.dispose();
  }

  int? get _cents {
    if (_amount != null) return _amount! * 100;
    final typed = double.tryParse(_other.text.replaceAll(',', '.'));
    return typed == null ? null : (typed * 100).round();
  }

  Future<void> _give() async {
    final api = context.read<AdpApi>();
    if (_monthly) {
      if (!await openPayment(await api.monthlyForm()) && mounted) say(context, 'La page HelloAsso n’a pas pu s’ouvrir.', isError: true);
      return;
    }
    if (!_form.currentState!.validate()) return;
    final checkout = await api.donate(amountCents: _cents!, projectId: _project, email: _email.text.trim(), anonymous: _anonymous);
    await Cache.write('pending_payment', checkout.ref);
    if (!await openPayment(checkout.url) && mounted) say(context, 'La page HelloAsso n’a pas pu s’ouvrir.', isError: true);
  }

  @override
  Widget build(BuildContext context) {
    final config = context.watch<ConfigCubit>().state;
    final projects = (context.watch<ProjectsCubit>().state.data ?? const <Project>[]).where((project) => project.stage != 'completed').toList();
    if (!projects.any((project) => project.id == _project)) _project = null;
    final cents = _cents;
    return Scaffold(
      extendBodyBehindAppBar: true, appBar: AdpBar(leading: const CloseTo(), title: const Text('Faire un don')),
      body: Form(
        key: _form,
        child: PageList(children: [
          if (!config.payments && !config.monthlyDonations)
            Blank(title: 'Les dons ouvrent bientôt', text: 'Le paiement en ligne n’est pas encore activé. Vous pouvez déjà écrire à l’équipe pour soutenir un projet.', action: 'Écrire à l’équipe', onAction: () => context.push('/contact'))
          else ...[
            if (config.monthlyDonations && config.payments) ...[
              SegmentedButton<bool>(segments: const [ButtonSegment(value: false, label: Text('Une fois')), ButtonSegment(value: true, label: Text('Chaque mois'))], selected: {_monthly}, showSelectedIcon: false, onSelectionChanged: (value) => setState(() => _monthly = value.first)),
              const SizedBox(height: Gap.xl),
            ],
            if (_monthly || !config.payments) ...[
              Text('Le don mensuel se règle sur le formulaire HelloAsso de l’association : vous y choisissez le montant, et vous pouvez l’arrêter quand vous voulez.', style: context.t.bodyLarge),
              const SizedBox(height: Gap.xl),
              ActionButton('Ouvrir le formulaire', key: const ValueKey('monthly'), onPressed: () { _monthly = true; return _give(); }),
            ] else ...[
              Semantics(header: true, child: Text('Combien souhaitez-vous donner ?', style: context.t.headlineSmall)),
              const SizedBox(height: Gap.l),
              Row(children: [
                for (final (index, amount) in _amounts.indexed) ...[if (index > 0) const SizedBox(width: Gap.s), Expanded(child: _Amount(amount, selected: _amount == amount, onTap: () { Haptic.tap(); FocusScope.of(context).unfocus(); setState(() { _amount = amount; _other.clear(); }); }))],
              ]),
              const SizedBox(height: Gap.l),
              Field('Autre montant', controller: _other, type: const TextInputType.numberWithOptions(decimal: true), formatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')), LengthLimitingTextInputFormatter(9)], suffix: const Padding(padding: EdgeInsets.all(16), child: Text('€')),
                  onChanged: (value) => setState(() => _amount = value.isEmpty ? 25 : null), validator: (_) => cents == null || cents < 100 ? 'Le don minimum est de 1 €.' : cents > 10000000 ? 'Pour un don de cette taille, écrivez-nous.' : null),
              if (projects.isNotEmpty) ...[
                Text('Pour quel projet ?', style: context.t.titleSmall),
                const SizedBox(height: 6),
                DropdownButtonFormField<String?>(
                  key: ValueKey(_project), initialValue: _project, isExpanded: true, borderRadius: Corner.control,
                  items: [const DropdownMenuItem(value: null, child: Text('Là où c’est le plus utile')), for (final project in projects) DropdownMenuItem(value: project.id, child: Text(project.title, overflow: TextOverflow.ellipsis))], onChanged: (value) => setState(() => _project = value),
                ),
                const SizedBox(height: Gap.l),
              ],
              Field('E-mail', controller: _email, type: TextInputType.emailAddress, autofill: const [AutofillHints.email], validator: needEmail, action: TextInputAction.done, helper: 'Pour la confirmation de HelloAsso et un merci de l’équipe.'),
              Group(children: [SwitchListTile(value: _anonymous, onChanged: (value) => setState(() => _anonymous = value), title: const Text('Don anonyme'), subtitle: const Text('Votre nom ne sera jamais cité'))]),
              const SizedBox(height: Gap.xl),
              ActionButton(cents == null || cents < 100 ? 'Continuer' : 'Donner ${euros(cents)}', icon: Icons.lock_outline_rounded, onPressed: _give),
              const SizedBox(height: Gap.m),
              Text('Paiement sur la page sécurisée de HelloAsso. ADP ne voit jamais votre carte.', style: context.t.bodySmall, textAlign: TextAlign.center),
            ],
          ],
        ]),
      ),
    );
  }
}

class _Amount extends StatelessWidget {
  const _Amount(this.amount, {required this.selected, required this.onTap});
  final int amount;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Pressable(
        label: '$amount euros', selected: selected, onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160), height: 60, alignment: Alignment.center,
          decoration: BoxDecoration(color: selected ? context.c.action : context.c.surface, borderRadius: Corner.control, border: Border.all(color: selected ? context.c.action : context.c.line, width: 1.5)),
          child: FittedBox(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Text('$amount €', style: context.t.titleLarge!.copyWith(color: selected ? context.c.onAction : context.c.ink)))),
        ),
      );
}
