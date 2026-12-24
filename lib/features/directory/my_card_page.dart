import 'package:adp_mobile/core/design/glass.dart';
import 'package:adp_mobile/core/design/components.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:adp_mobile/data/adp_api.dart';
import 'package:adp_mobile/data/models.dart';
import 'package:adp_mobile/state/load_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

class MyCardPage extends StatelessWidget {
  const MyCardPage({super.key});
  @override
  Widget build(BuildContext context) => BlocProvider(
        create: (context) => LoadCubit<DirectoryCard>.direct(context.read<AdpApi>().myCard)..load(),
        child: Scaffold(
          extendBodyBehindAppBar: true, appBar: AdpBar(leading: const CloseTo(), title: const Text('Ma fiche')),
          body: BlocBuilder<LoadCubit<DirectoryCard>, Loaded<DirectoryCard>>(builder: (context, state) => PageList(children: [LoadView(state, retry: context.read<LoadCubit<DirectoryCard>>().load, builder: _Form.new)])),
        ),
      );
}

class _Form extends StatefulWidget {
  const _Form(this.card);
  final DirectoryCard card;
  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  late bool _visible = widget.card.visible;
  late final _city = TextEditingController(text: widget.card.city), _sector = TextEditingController(text: widget.card.sector), _skills = TextEditingController(text: widget.card.skills.join(', '));

  @override
  void dispose() {
    _city.dispose();
    _sector.dispose();
    _skills.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final skills = _skills.text.split(',').map((skill) => skill.trim()).where((skill) => skill.isNotEmpty).toSet().toList();
    if (skills.length > 12) return say(context, 'Douze compétences au maximum.', isError: true);
    await context.read<AdpApi>().saveCard({'visible': _visible, 'city': _city.text.trim(), 'sector': _sector.text.trim(), 'skills': skills});
    if (!mounted) return;
    say(context, _visible ? 'Votre fiche est visible dans l’annuaire' : 'Votre fiche est enregistrée, et reste cachée');
    context.pop();
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (widget.card.blocked) const Padding(padding: EdgeInsets.only(bottom: Gap.l), child: Note('L’équipe ADP a masqué votre fiche après un signalement. Écrivez-lui pour en parler.', tone: Tone.warn)),
        Group(children: [SwitchListTile(value: _visible, onChanged: (value) => setState(() => _visible = value), title: const Text('Apparaître dans l’annuaire'), subtitle: const Text('Les personnes connectées voient votre nom, votre pays et ce que vous écrivez ici. Jamais votre e-mail.'))]),
        const SizedBox(height: Gap.xl),
        Field('Ville', controller: _city, capitalize: TextCapitalization.words, maxLength: 100, autofill: const [AutofillHints.addressCity]),
        Field('Métier ou secteur', controller: _sector, capitalize: TextCapitalization.sentences, maxLength: 120),
        Field('Compétences', controller: _skills, hint: 'Architecture, arabe, comptabilité', helper: 'Séparées par des virgules, douze au plus.'),
        ActionButton('Enregistrer', onPressed: _save),
      ]);
}
