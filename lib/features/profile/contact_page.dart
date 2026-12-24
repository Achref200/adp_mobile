import 'package:adp_mobile/core/design/glass.dart';
import 'package:adp_mobile/core/design/components.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:adp_mobile/core/platform/links.dart';
import 'package:adp_mobile/data/adp_api.dart';
import 'package:adp_mobile/state/app_cubits.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

const contactTopics = {'question': 'Une question', 'volunteering': 'Bénévolat', 'investment': 'Investissement', 'summit': 'Diaspora Summit', 'awards': 'Excellence Awards', 'account': 'Mon compte'};

/// One form for everything that needs a person: it never pretends to be more than a message.
class ContactPage extends StatefulWidget {
  const ContactPage({super.key, required this.topic, this.about});
  final String topic;

  /// What was picked on a service page: it starts the message.
  final String? about;
  @override
  State<ContactPage> createState() => _ContactPageState();
}

class _ContactPageState extends State<ContactPage> {
  final _form = GlobalKey<FormState>();
  late final _body = TextEditingController(text: widget.about == null ? null : 'Ce qui m’intéresse : ${widget.about}.\n\n');
  late final _user = context.read<SessionCubit>().state.user;
  late final _name = TextEditingController(text: _user?.name), _email = TextEditingController(text: _user?.email);
  late String _topic = contactTopics.containsKey(widget.topic) ? widget.topic : 'question';
  bool _sent = false;

  @override
  void dispose() {
    _body.dispose();
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  (String, String) get _words => switch (_topic) {
        'volunteering' => ('Donner de son temps', 'Dites ce que vous savez faire, vos disponibilités, et si vous êtes sur l’île ou à distance.'),
        'investment' => ('Investir à Djerba', 'Décrivez votre idée ou votre domaine. L’équipe vous recontacte ; aucun paiement ne se fait dans l’application.'),
        'summit' => ('Djerba Diaspora Summit', 'Une intervention, un partenariat, une question : écrivez à l’équipe.'),
        'awards' => ('Excellence Awards', 'Proposez une personne ou une école, et dites pourquoi.'),
        'account' => ('Aide sur mon compte', 'Expliquez ce qui bloque. Ne donnez jamais votre mot de passe.'),
        _ => ('Écrire à l’équipe', 'Une question, une idée, un problème : une personne vous lit.'),
      };

  Future<void> _send() async {
    if (!_form.currentState!.validate()) return;
    await context.read<AdpApi>().sendMessage({'topic': _topic, 'name': _name.text.trim(), 'email': _email.text.trim(), 'body': _body.text.trim()});
    if (mounted) setState(() => _sent = true);
  }

  @override
  Widget build(BuildContext context) {
    final config = context.watch<ConfigCubit>().state;
    final (title, hint) = _words;
    return Scaffold(
      extendBodyBehindAppBar: true, appBar: AdpBar(leading: const CloseTo()),
      body: Form(
        key: _form,
        child: PageList(children: [
          if (_sent)
            Blank(title: 'Message envoyé', text: 'L’équipe vous répondra à ${_email.text.trim()}.', action: 'Fermer', onAction: () => context.canPop() ? context.pop() : context.go('/home'))
          else ...[
            Semantics(header: true, child: Text(title, style: context.t.displaySmall)),
            const SizedBox(height: Gap.s),
            Text(hint, style: context.t.bodyMedium!.copyWith(color: context.c.muted)),
            const SizedBox(height: Gap.xl),
            Text('Sujet', style: context.t.titleSmall),
            const SizedBox(height: Gap.s),
            Wrap(spacing: Gap.s, runSpacing: Gap.xs, children: [for (final entry in contactTopics.entries) ChoiceChip(label: Text(entry.value), selected: _topic == entry.key, onSelected: (_) => setState(() => _topic = entry.key))]),
            const SizedBox(height: Gap.xl),
            Field('Votre message', controller: _body, lines: 5, capitalize: TextCapitalization.sentences, validator: need(10, 'Écrivez une phrase ou deux.')),
            Field('Nom', controller: _name, capitalize: TextCapitalization.words, autofill: const [AutofillHints.name], validator: need(2, 'Entrez votre nom.')),
            Field('E-mail', controller: _email, type: TextInputType.emailAddress, autofill: const [AutofillHints.email], validator: needEmail, action: TextInputAction.done),
            ActionButton('Envoyer', onPressed: _send),
            if (config.contactEmail != null || config.contactPhone != null) ...[
              const SectionTitle('Autrement'),
              Group(children: [
                if (config.contactEmail != null) ActionRow(config.contactEmail!, icon: Icons.mail_outline_rounded, onTap: () => openOutside(Uri(scheme: 'mailto', path: config.contactEmail))),
                if (config.contactPhone != null) ActionRow(config.contactPhone!, icon: Icons.phone_outlined, onTap: () => openOutside(Uri(scheme: 'tel', path: config.contactPhone!.replaceAll(' ', '')))),
              ]),
            ],
          ],
        ]),
      ),
    );
  }
}
