import 'package:adp_mobile/core/design/components.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:adp_mobile/core/storage/cache.dart';
import 'package:adp_mobile/data/models.dart';
import 'package:adp_mobile/features/auth/auth_frame.dart';
import 'package:adp_mobile/features/auth/countries.dart';
import 'package:adp_mobile/features/auth/external_sign_in.dart';
import 'package:adp_mobile/features/referral/invite_code_field.dart';
import 'package:adp_mobile/state/app_cubits.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key, this.from});
  final String? from;
  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _button = GlobalKey<ActionButtonState>();
  final _form = GlobalKey<FormState>();
  final _first = TextEditingController(), _last = TextEditingController(), _email = TextEditingController(), _password = TextEditingController(), _code = TextEditingController();
  final Set<String> _interests = {};

  /// Who you are, then how you sign in.
  int _step = 0;
  String? _country;
  late final _terms = TapGestureRecognizer()..onTap = () => context.push('/legal/terms');
  late final _privacy = TapGestureRecognizer()..onTap = () => context.push('/legal/privacy');

  @override
  void initState() {
    super.initState();
    Cache.read('invite_code').then((code) => mounted && code is String ? setState(() => _code.text = code) : null);
  }

  @override
  void dispose() {
    for (final controller in [_first, _last, _email, _password, _code]) {
      controller.dispose();
    }
    _terms.dispose();
    _privacy.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    await context.read<SessionCubit>().register({
      'firstName': _first.text.trim(), 'lastName': _last.text.trim(), 'email': _email.text.trim(), 'country': _country, 'password': _password.text, 'interests': _interests.toList(),
      if (_code.text.trim().isNotEmpty) 'referralCode': _code.text.trim(),
    });
    TextInput.finishAutofillContext();
  }

  Future<void> _continue() async {
    if (_form.currentState!.validate()) setState(() => _step = 1);
  }

  @override
  Widget build(BuildContext context) {
    final link = TextStyle(color: context.c.action, decoration: TextDecoration.underline);
    final who = [
      AuthSwitch(creating: true, from: widget.from),
      InviteCodeField(controller: _code),
      ExternalSignIn(from: widget.from, inviteCode: () => _code.text.trim()),
      Field('Prénom', controller: _first, capitalize: TextCapitalization.words, autofill: const [AutofillHints.givenName], validator: need(1, 'Entrez votre prénom.')),
      Field('Nom', controller: _last, capitalize: TextCapitalization.words, autofill: const [AutofillHints.familyName], validator: need(1, 'Entrez votre nom.')),
      CountryField(value: _country, onChanged: (value) => setState(() => _country = value)),
      ActionButton('Continuer', onPressed: _continue),
    ];
    final access = [
      Field('E-mail', controller: _email, type: TextInputType.emailAddress, autofill: const [AutofillHints.username, AutofillHints.email], validator: needEmail),
      PasswordField('Mot de passe', controller: _password, isNew: true, onSubmitted: () => _button.currentState?.press()),
      Text('Ce qui vous intéresse (facultatif)', style: context.t.titleSmall),
      const SizedBox(height: Gap.s),
      InterestChips(selected: _interests, onChanged: () => setState(() {})),
      const SizedBox(height: Gap.xl),
      ActionButton('Créer mon compte', key: _button, onPressed: _submit),
      const SizedBox(height: Gap.m),
      Text.rich(
        TextSpan(text: 'En créant un compte, vous acceptez les ', children: [TextSpan(text: 'conditions d’utilisation', style: link, recognizer: _terms), const TextSpan(text: ' et la '), TextSpan(text: 'politique de confidentialité', style: link, recognizer: _privacy), const TextSpan(text: '.')]),
        style: context.t.bodySmall, textAlign: TextAlign.center,
      ),
    ];
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (popped, _) => popped ? null : setState(() => _step = 0),
      child: Form(
        key: _form,
        child: AutofillGroup(
          child: AuthFrame(
            title: _step == 0 ? 'Rejoindre ADP' : 'Bienvenue, ${_first.text.trim()}',
            text: _step == 0 ? 'Un compte gratuit pour suivre l’association. L’adhésion vient ensuite, si vous le souhaitez.' : 'Il ne reste que vos accès.',
            turn: _step.toDouble(), above: _Steps(_step),
            leading: _step == 0 ? const CloseTo() : IconButton(tooltip: 'Étape précédente', onPressed: () => setState(() => _step = 0), icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 21)),
            children: [
              AnimatedSwitcher(
                duration: Duration(milliseconds: context.reduceMotion ? 0 : 260), switchInCurve: Curves.easeOutCubic, switchOutCurve: const Threshold(0),
                transitionBuilder: (child, run) => FadeTransition(opacity: run, child: SlideTransition(position: Tween(begin: Offset(_step == 0 ? -.06 : .06, 0), end: Offset.zero).animate(run), child: child)),
                layoutBuilder: (current, _) => current ?? const SizedBox.shrink(),
                child: Column(key: ValueKey(_step), crossAxisAlignment: CrossAxisAlignment.stretch, children: _step == 0 ? who : access),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Steps extends StatelessWidget {
  const _Steps(this.step);
  final int step;
  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Étape ${step + 1} sur 2',
        child: Row(children: [
          for (var i = 0; i < 2; i++)
            AnimatedContainer(duration: Duration(milliseconds: context.reduceMotion ? 0 : 260), curve: Curves.easeOutCubic, width: i == step ? 36 : 14, height: 6, margin: const EdgeInsets.only(right: 6), decoration: ShapeDecoration(shape: const StadiumBorder(), color: i <= step ? context.c.lime : Colors.white.withValues(alpha: .3))),
        ]),
      );
}

class InterestChips extends StatelessWidget {
  const InterestChips({super.key, required this.selected, required this.onChanged});
  final Set<String> selected;
  final VoidCallback onChanged;
  @override
  Widget build(BuildContext context) => Wrap(spacing: Gap.s, runSpacing: Gap.xs, children: [
        for (final entry in interestLabels.entries) FilterChip(label: Text(entry.value), selected: selected.contains(entry.key), onSelected: (on) { on ? selected.add(entry.key) : selected.remove(entry.key); onChanged(); }),
      ]);
}
