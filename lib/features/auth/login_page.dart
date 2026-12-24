import 'package:adp_mobile/core/design/components.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:adp_mobile/features/auth/auth_frame.dart';
import 'package:adp_mobile/features/auth/external_sign_in.dart';
import 'package:adp_mobile/state/app_cubits.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, this.from});
  final String? from;
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _button = GlobalKey<ActionButtonState>();
  final _form = GlobalKey<FormState>(), _email = TextEditingController(), _password = TextEditingController();
  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    await context.read<SessionCubit>().login(_email.text, _password.text);
    TextInput.finishAutofillContext();
  }

  @override
  Widget build(BuildContext context) => Form(
        key: _form,
        child: AutofillGroup(
          child: AuthFrame(
            title: 'Connexion', text: widget.from == null ? 'Retrouvez votre adhésion, vos dons et votre e-Pass.' : 'Connectez-vous pour continuer. Vous reviendrez au même endroit.',
            children: [
              AuthSwitch(creating: false, from: widget.from),
              ExternalSignIn(from: widget.from),
              Field('E-mail', controller: _email, type: TextInputType.emailAddress, autofill: const [AutofillHints.username, AutofillHints.email], validator: needEmail),
              PasswordField('Mot de passe', controller: _password, onSubmitted: () => _button.currentState?.press()),
              ActionButton('Se connecter', key: _button, onPressed: _submit),
              const SizedBox(height: Gap.s),
              TextButton(onPressed: () => context.push(Uri(path: '/reset', queryParameters: {if (_email.text.isNotEmpty) 'email': _email.text}).toString()), child: const Text('Mot de passe oublié ?')),
            ],
          ),
        ),
      );
}
