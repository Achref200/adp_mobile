import 'package:adp_mobile/core/design/components.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:adp_mobile/data/adp_api.dart';
import 'package:adp_mobile/features/auth/auth_frame.dart';
import 'package:adp_mobile/state/app_cubits.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

/// E-mail, then the code received and the new password, on the same page.
class ResetPage extends StatefulWidget {
  const ResetPage({super.key, this.email});
  final String? email;
  @override
  State<ResetPage> createState() => _ResetPageState();
}

class _ResetPageState extends State<ResetPage> {
  final _button = GlobalKey<ActionButtonState>();
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.email);
  final _code = TextEditingController(), _password = TextEditingController();
  bool _sent = false;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (needEmail(_email.text.trim()) != null) {
      _form.currentState!.validate();
      return;
    }
    await context.read<AdpApi>().forgotPassword(_email.text);
    if (mounted) setState(() => _sent = true);
  }

  Future<void> _reset() async {
    if (!_form.currentState!.validate()) return;
    final router = GoRouter.of(context);
    await context.read<SessionCubit>().resetPassword(_email.text, _code.text, _password.text);
    router.go('/home');
  }

  @override
  Widget build(BuildContext context) {
    final config = context.watch<ConfigCubit>().state;
    return Form(
      key: _form,
      child: AuthFrame(
        title: 'Nouveau mot de passe', text: _sent ? 'Entrez le code reçu, puis choisissez votre mot de passe.' : 'Nous vous envoyons un code par e-mail.', turn: _sent ? 1 : 0, leading: const CloseTo(path: '/login'),
        children: [
          if (!config.passwordReset)
            Note('L’envoi automatique de codes n’est pas encore activé. Écrivez à l’équipe ADP, qui vous aidera à retrouver votre compte.', action: 'Écrire à l’équipe', onAction: () => context.push('/contact?topic=account'))
          else ...[
            Field('E-mail', controller: _email, type: TextInputType.emailAddress, autofill: const [AutofillHints.email], validator: needEmail),
            if (!_sent)
              ActionButton('Recevoir un code', onPressed: _send)
            else ...[
              const Note('Si un compte existe avec cette adresse, un code à 6 chiffres vient de partir. Il est valable 20 minutes. Pensez à regarder dans les indésirables.'),
              const SizedBox(height: Gap.xl),
              Field('Code reçu', controller: _code, type: TextInputType.number, autofill: const [AutofillHints.oneTimeCode], formatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)], validator: need(6, 'Le code a 6 chiffres.')),
              PasswordField('Nouveau mot de passe', controller: _password, isNew: true, onSubmitted: () => _button.currentState?.press()),
              ActionButton('Changer mon mot de passe', key: _button, onPressed: _reset),
              const SizedBox(height: Gap.s),
              ActionButton('Renvoyer un code', quiet: true, onPressed: _send),
            ],
          ],
        ],
      ),
    );
  }
}
