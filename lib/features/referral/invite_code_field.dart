import 'dart:async';
import 'package:adp_mobile/core/design/components.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:adp_mobile/core/network/api_client.dart';
import 'package:adp_mobile/data/adp_api.dart';
import 'package:adp_mobile/data/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

final inviteFormatters = [
  FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')), LengthLimitingTextInputFormatter(6),
  TextInputFormatter.withFunction((_, value) => value.copyWith(text: value.text.toUpperCase())),
];

/// Folded away for the many who have no code. Once the six characters are there, it says whose code it is.
class InviteCodeField extends StatefulWidget {
  const InviteCodeField({super.key, required this.controller, this.startOpen = false, this.onKnown});
  final TextEditingController controller;
  final bool startOpen;
  final ValueChanged<bool>? onKnown;
  @override
  State<InviteCodeField> createState() => _InviteCodeFieldState();
}

class _InviteCodeFieldState extends State<InviteCodeField> {
  late bool _open = widget.startOpen;
  Person? _person;
  String? _problem;
  String _checked = '';

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_check);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void dispose() {
    widget.controller.removeListener(_check);
    super.dispose();
  }

  Future<void> _check() async {
    final code = widget.controller.text.trim().toUpperCase();
    if (code == _checked || !mounted) return;
    _checked = code;
    setState(() {
      _open = _open || code.isNotEmpty;
      _person = null;
      _problem = null;
    });
    widget.onKnown?.call(false);
    if (code.length < 6) return;
    try {
      final person = await context.read<AdpApi>().referrer(code);
      if (mounted && _checked == code) setState(() => _person = person);
      if (mounted && _checked == code) widget.onKnown?.call(true);
    } on ApiException catch (error) {
      if (mounted && _checked == code) setState(() => _problem = error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_open) return Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.only(bottom: Gap.l), child: TextButton.icon(onPressed: () => setState(() => _open = true), icon: const Icon(Icons.card_giftcard_rounded, size: 20), label: const Text('J’ai un code d’invitation'), style: TextButton.styleFrom(padding: const EdgeInsets.only(right: Gap.m)))));
    final person = _person;
    if (person != null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: Gap.xl),
        child: Note('Code ${widget.controller.text.toUpperCase()}', title: 'Invitation de ${person.firstName} ${person.lastInitial}.', tone: Tone.good, icon: Icons.person_add_alt_1_rounded, action: 'Changer de code', onAction: widget.controller.clear),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Field('Code d’invitation (facultatif)', controller: widget.controller, hint: 'ABC234', formatters: inviteFormatters, capitalize: TextCapitalization.characters, helper: 'Six lettres ou chiffres, donnés par la personne qui vous invite.'),
      if (_problem != null) Padding(padding: const EdgeInsets.only(bottom: Gap.xl), child: Note(_problem!, tone: Tone.bad)),
    ]);
  }
}
