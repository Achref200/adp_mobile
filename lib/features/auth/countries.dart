import 'package:adp_mobile/core/design/tokens.dart';
import 'package:flutter/material.dart';

const _countries = [
  'Tunisie', 'France', 'Allemagne', 'Algérie', 'Arabie saoudite', 'Argentine', 'Australie', 'Autriche', 'Bahreïn', 'Belgique', 'Brésil', 'Cameroun', 'Canada', 'Chine', 'Congo (RDC)', 'Côte d’Ivoire', 'Danemark', 'Égypte',
  'Émirats arabes unis', 'Espagne', 'États-Unis', 'Finlande', 'Gabon', 'Grèce', 'Hongrie', 'Inde', 'Irlande', 'Italie', 'Japon', 'Jordanie', 'Koweït', 'Liban', 'Libye', 'Luxembourg', 'Mali', 'Malte', 'Maroc', 'Mauritanie', 'Niger',
  'Norvège', 'Oman', 'Pays-Bas', 'Pologne', 'Portugal', 'Qatar', 'République tchèque', 'Roumanie', 'Royaume-Uni', 'Russie', 'Sénégal', 'Singapour', 'Suède', 'Suisse', 'Tchad', 'Togo', 'Turquie', 'Autre pays',
];

/// The two most likely answers first, then the alphabet. A country already saved with another spelling is kept.
class CountryField extends StatelessWidget {
  const CountryField({super.key, required this.value, required this.onChanged});
  final String? value;
  final ValueChanged<String?> onChanged;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: Gap.l),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ExcludeSemantics(child: Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('Pays de résidence', style: context.t.titleSmall))),
          Semantics(
            label: 'Pays de résidence',
            child: DropdownButtonFormField<String>(
              key: ValueKey(value), initialValue: value, isExpanded: true, menuMaxHeight: 420, borderRadius: Corner.control, hint: const Text('Choisir'),
              items: [for (final country in {if (value != null) value!, ..._countries}) DropdownMenuItem(value: country, child: Text(country))], onChanged: onChanged, validator: (value) => value == null ? 'Choisissez votre pays.' : null,
            ),
          ),
        ]),
      );
}
