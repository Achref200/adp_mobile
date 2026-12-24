import 'package:adp_mobile/core/design/glass.dart';
import 'package:adp_mobile/core/design/components.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:adp_mobile/features/auth/countries.dart';
import 'package:adp_mobile/features/auth/register_page.dart';
import 'package:adp_mobile/state/app_cubits.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

/// Also the short second step after Google or Apple, which never give the country.
class EditProfilePage extends StatefulWidget {
  const EditProfilePage({super.key, this.welcome = false});
  final bool welcome;
  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  final _form = GlobalKey<FormState>();
  late final _user = context.read<SessionCubit>().state.user;
  late final _first = TextEditingController(text: _user?.firstName), _last = TextEditingController(text: _user?.lastName);
  late String? _country = (_user?.country.trim().isEmpty ?? true) ? null : _user!.country;
  late final Set<String> _interests = {...?_user?.interests};

  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    await context.read<SessionCubit>().update({'firstName': _first.text.trim(), 'lastName': _last.text.trim(), 'country': _country, 'interests': _interests.toList()});
    if (!mounted) return;
    say(context, widget.welcome ? 'Bienvenue ${_first.text.trim()} !' : 'Enregistré');
    context.canPop() ? context.pop() : context.go('/home');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        extendBodyBehindAppBar: true, appBar: AdpBar(leading: const CloseTo(), title: widget.welcome ? null : const Text('Mes informations')),
        body: Form(
          key: _form,
          child: PageList(children: [
            if (widget.welcome) ...[
              Semantics(header: true, child: Text('Encore un mot sur vous', style: context.t.displaySmall)),
              const SizedBox(height: Gap.s),
              Text('Votre compte est créé. Votre pays aide l’association à connaître sa communauté.', style: context.t.bodyMedium!.copyWith(color: context.c.muted)),
              const SizedBox(height: Gap.xl),
            ],
            Field('Prénom', controller: _first, capitalize: TextCapitalization.words, autofill: const [AutofillHints.givenName], validator: need(1, 'Entrez votre prénom.')),
            Field('Nom', controller: _last, capitalize: TextCapitalization.words, autofill: const [AutofillHints.familyName], validator: need(1, 'Entrez votre nom.')),
            CountryField(value: _country, onChanged: (value) => setState(() => _country = value)),
            Text('Ce qui vous intéresse (facultatif)', style: context.t.titleSmall),
            const SizedBox(height: Gap.s),
            InterestChips(selected: _interests, onChanged: () => setState(() {})),
            const SizedBox(height: Gap.xl),
            ActionButton(widget.welcome ? 'Continuer' : 'Enregistrer', onPressed: _save),
          ]),
        ),
      );
}
