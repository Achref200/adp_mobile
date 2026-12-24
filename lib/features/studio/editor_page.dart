import 'package:adp_mobile/core/design/glass.dart';
import 'package:adp_mobile/core/design/components.dart';
import 'package:adp_mobile/core/design/cover.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:adp_mobile/core/format.dart';
import 'package:adp_mobile/data/adp_api.dart';
import 'package:adp_mobile/data/models.dart';
import 'package:adp_mobile/features/news/news_page.dart';
import 'package:adp_mobile/features/projects/projects_page.dart';
import 'package:adp_mobile/features/studio/studio_page.dart';
import 'package:adp_mobile/state/app_cubits.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

/// Writing, proofreading and publishing one item.
class EditorPage extends StatefulWidget {
  const EditorPage({super.key, required this.type, this.content});
  final String type;
  final Content? content;
  @override
  State<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends State<EditorPage> {
  final _form = GlobalKey<FormState>();
  late final Content? _old = widget.content;
  late final Project? _project = _old is Project ? _old : null;
  late final Article? _article = _old is Article ? _old : null;
  late final AdpEvent? _event = _old is AdpEvent ? _old : null;
  late String? _id = _old?.id, _cover = _old?.cover;
  late final String _status = _old?.status ?? 'draft';

  late final _title = TextEditingController(text: _old?.title), _summary = TextEditingController(text: _old?.summary), _body = TextEditingController(text: _old?.body);
  late final _location = TextEditingController(text: _project?.location ?? _event?.location ?? (_old == null ? 'Djerba' : ''));
  late final _domain = TextEditingController(text: _project?.category), _target = TextEditingController(text: _project?.targetCents == null ? '' : '${_project!.targetCents! ~/ 100}');
  late final _schools = TextEditingController(text: _project?.beneficiaries.join('\n'));
  late final List<(TextEditingController, bool)> _steps = [for (final step in _project?.milestones ?? const <Milestone>[]) (TextEditingController(text: step.title), step.done)];
  late String _category = _article?.category ?? 'association', _stage = _project?.stage ?? 'ongoing';
  late String? _linked = _article?.projectId;
  late double _progress = _project?.progress ?? 0;
  late bool _open = _event?.registrationOpen ?? true;
  late DateTime? _starts = _event?.startsAt.toLocal(), _ends = _event?.endsAt?.toLocal();
  bool _touched = false, _saved = false, _uploading = false;

  bool get _isAdmin => context.read<SessionCubit>().state.user?.isAdmin ?? false;
  void _touch() => _touched ? null : setState(() => _touched = true);

  @override
  void dispose() {
    for (final controller in [_title, _summary, _body, _location, _domain, _target, _schools, for (final (step, _) in _steps) step]) {
      controller.dispose();
    }
    super.dispose();
  }

  Json get _json => {
        'title': _title.text.trim(), 'body': _body.text.trim().isEmpty ? null : _body.text.trim(), 'coverImageUrl': _cover,
        ...switch (widget.type) {
          'news' => {'category': _category, 'excerpt': _summary.text.trim(), 'projectId': _linked},
          'projects' => {
              'category': _domain.text.trim(), 'summary': _summary.text.trim(), 'location': _location.text.trim(), 'stage': _stage, 'progress': _stage == 'completed' ? 1 : (_progress * 100).round() / 100,
              'targetCents': (int.tryParse(_target.text) ?? 0) > 0 ? int.parse(_target.text) * 100 : null, 'featured': _project?.featured ?? false,
              'milestones': [for (final (step, done) in _steps) if (step.text.trim().length > 1) {'title': step.text.trim(), 'done': done}],
              'beneficiaries': [for (final name in _schools.text.split('\n')) if (name.trim().length > 1) name.trim()],
            },
          _ => {'summary': _summary.text.trim(), 'location': _location.text.trim(), 'startsAt': _starts?.toUtc().toIso8601String(), 'endsAt': _ends?.toUtc().toIso8601String(), 'registrationOpen': _open},
        },
      };

  /// Returns false when something is missing.
  Future<bool> _save() async {
    if (!_form.currentState!.validate()) {
      say(context, 'Il manque une information plus haut.', isError: true);
      return false;
    }
    if (widget.type == 'events') {
      if (_starts == null) { say(context, 'Choisissez la date de l’événement.', isError: true); return false; }
      if (_ends != null && !_ends!.isAfter(_starts!)) { say(context, 'La fin doit venir après le début.', isError: true); return false; }
    }
    final id = await context.read<AdpApi>().saveContent(widget.type, _json, id: _id);
    if (mounted) setState(() { _id = id; _touched = false; _saved = true; });
    return true;
  }

  void _leave(String message) {
    say(context, message);
    setState(() { _saved = true; _touched = false; });
    // After the frame that lets the page close.
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? context.pop(true) : null);
  }

  Future<void> _draft() async {
    if (await _save() && mounted) _leave(_status == 'published' ? 'Modifications en ligne' : 'Enregistré');
  }

  Future<void> _submit() async {
    final api = context.read<AdpApi>();
    if (!await _save()) return;
    await api.contentAction(widget.type, _id!, 'submit');
    if (mounted) _leave('Envoyé à la relecture');
  }

  Future<void> _publish() async {
    final api = context.read<AdpApi>();
    if (!await _save() || !mounted) return;
    var notify = false;
    final go = await openSheet<bool>(context, title: 'Mettre en ligne ?', builder: (sheet) => StatefulBuilder(builder: (sheet, update) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('« ${_title.text.trim()} » sera visible par tout le monde.', style: sheet.t.bodyMedium),
          const SizedBox(height: Gap.l),
          Group(children: [SwitchListTile(value: notify, onChanged: (value) => update(() => notify = value), title: const Text('Prévenir tous les comptes'), subtitle: const Text('À garder pour les nouvelles importantes'))]),
          const SizedBox(height: Gap.xl),
          ActionButton('Mettre en ligne', onPressed: () async => Navigator.pop(sheet, true)),
        ])));
    if (go != true) return;
    await api.contentAction(widget.type, _id!, 'publish', {'notify': notify});
    if (mounted) _leave('C’est en ligne');
  }

  Future<void> _reject() async {
    final reason = await askText(context, title: 'Demander une correction', label: 'Que faut-il changer ?', action: 'Renvoyer à la rédaction');
    if (reason == null || !mounted) return;
    if (await attempt(context, () => context.read<AdpApi>().contentAction(widget.type, _id!, 'reject', {'reason': reason})) && mounted) _leave('Renvoyé avec votre remarque');
  }

  Future<void> _unpublish() async {
    if (!await confirm(context, title: 'Retirer de l’application ?', text: 'Le texte redevient un brouillon. Rien n’est perdu.', action: 'Retirer') || !mounted) return;
    if (await attempt(context, () => context.read<AdpApi>().contentAction(widget.type, _id!, 'unpublish')) && mounted) _leave('Retiré de l’application');
  }

  Future<void> _remove() async {
    if (!await confirm(context, title: 'Supprimer ?', text: '« ${_title.text.trim()} » sera effacé définitivement.', action: 'Supprimer', danger: true) || !mounted) return;
    if (await attempt(context, () => context.read<AdpApi>().deleteContent(widget.type, _id!)) && mounted) _leave('Supprimé');
  }

  Future<void> _photo() async {
    final api = context.read<AdpApi>();
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1800, maxHeight: 1800, imageQuality: 82, requestFullMetadata: false);
    if (file == null || !mounted) return;
    setState(() => _uploading = true);
    await attempt(context, () async {
      final url = await api.uploadPhoto(await file.readAsBytes());
      if (mounted) setState(() { _cover = url; _touched = true; });
    });
    if (mounted) setState(() => _uploading = false);
  }

  void _preview() => openSheet<void>(context, title: _title.text.trim().isEmpty ? 'Sans titre' : _title.text.trim(), builder: (sheet) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Cover(url: _cover, seed: _title.text), const SizedBox(height: Gap.l), Text(_summary.text.trim(), style: sheet.t.bodyLarge!.copyWith(fontWeight: FontWeight.w500)), const SizedBox(height: Gap.l), if (_body.text.trim().isNotEmpty) Prose(_body.text),
      ]));

  Future<void> _pick({required bool end}) async {
    final current = (end ? _ends : _starts) ?? _starts ?? DateTime.now().add(const Duration(days: 14));
    final date = await showDatePicker(context: context, initialDate: current, firstDate: DateTime(2020), lastDate: DateTime.now().add(const Duration(days: 1100)));
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(current));
    if (time == null || !mounted) return;
    setState(() {
      final picked = DateTime(date.year, date.month, date.day, time.hour, time.minute);
      end ? _ends = picked : _starts = picked;
      _touched = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final projects = context.watch<ProjectsCubit>().state.data ?? const <Project>[];
    final online = _status == 'published';
    return PopScope(
      canPop: !_touched,
      onPopInvokedWithResult: (popped, _) async {
        if (popped) return;
        if (await confirm(context, title: 'Quitter sans enregistrer ?', text: 'Vos derniers changements seront perdus.', action: 'Quitter', danger: true) && context.mounted) {
          setState(() => _touched = false);
          WidgetsBinding.instance.addPostFrameCallback((_) => context.mounted ? context.pop(_saved) : null);
        }
      },
      child: Scaffold(
        extendBodyBehindAppBar: true, appBar: AdpBar(
          leading: const CloseTo(path: '/studio'),
          title: Text(_old == null ? contentTypes[widget.type]!.$2 : 'Modifier'),
          actions: [
            TextButton(onPressed: _preview, child: const Text('Aperçu')),
            if (_id != null) PopupMenuButton<VoidCallback>(tooltip: 'Autres actions', onSelected: (action) => action(), itemBuilder: (_) => [if (online && _isAdmin) PopupMenuItem(value: _unpublish, child: const Text('Retirer de l’application')), if (!online) PopupMenuItem(value: _remove, child: const Text('Supprimer'))]),
          ],
        ),
        body: Form(
          key: _form, onChanged: _touch,
          child: PageList(children: [
            if (_old != null) Padding(padding: const EdgeInsets.only(bottom: Gap.l), child: Align(alignment: Alignment.centerLeft, child: Tag(statusLabels[_status] ?? _status, tone: statusTone(_status)))),
            if (_old?.reviewNote != null && _status == 'rejected') Padding(padding: const EdgeInsets.only(bottom: Gap.xl), child: Note(_old!.reviewNote!, title: 'À corriger', tone: Tone.warn, icon: Icons.edit_note_rounded)),
            Stack(alignment: Alignment.center, children: [Cover(url: _cover, seed: _title.text), if (_uploading) const CircularProgressIndicator()]),
            const SizedBox(height: Gap.s),
            Row(children: [
              TextButton.icon(onPressed: _uploading ? null : _photo, icon: const Icon(Icons.photo_outlined, size: 20), label: Text(_cover == null ? 'Ajouter une photo' : 'Changer la photo')),
              if (_cover != null) TextButton(onPressed: () => setState(() { _cover = null; _touched = true; }), style: TextButton.styleFrom(foregroundColor: context.c.muted), child: const Text('Retirer')),
            ]),
            Text('Sans photo, un motif ADP est dessiné.', style: context.t.bodySmall),
            const SizedBox(height: Gap.xl),
            Field('Titre', controller: _title, capitalize: TextCapitalization.sentences, maxLength: 200, validator: need(3, 'Donnez un titre.')),
            Field('En bref', controller: _summary, lines: 2, maxLength: 400, capitalize: TextCapitalization.sentences, helper: 'Une ou deux phrases, visibles dans les listes.', validator: need(10, 'Écrivez au moins une phrase.')),
            if (widget.type == 'news') ...[
              Text('Rubrique', style: context.t.titleSmall),
              const SizedBox(height: Gap.s),
              FilterRow(all: null, options: newsLabels, value: _category, onChanged: (value) => setState(() { _category = value ?? _category; _touched = true; })),
              Text('Projet concerné (facultatif)', style: context.t.titleSmall),
              const SizedBox(height: 6),
              DropdownButtonFormField<String?>(initialValue: projects.any((project) => project.id == _linked) ? _linked : null, isExpanded: true, borderRadius: Corner.control, items: [const DropdownMenuItem(value: null, child: Text('Aucun')), for (final project in projects) DropdownMenuItem(value: project.id, child: Text(project.title, overflow: TextOverflow.ellipsis))], onChanged: (value) => _linked = value),
              const SizedBox(height: Gap.l),
            ] else
              Field('Lieu', controller: _location, capitalize: TextCapitalization.words, validator: need(2, 'Indiquez un lieu.')),
            if (widget.type == 'events') ...[
              Group(children: [
                ActionRow('Début', detail: _starts == null ? 'À choisir' : '${longDate(_starts!)}, ${hour(_starts!)}', icon: Icons.event_outlined, onTap: () => _pick(end: false)),
                ActionRow('Fin (facultatif)', detail: _ends == null ? 'Non précisée' : '${longDate(_ends!)}, ${hour(_ends!)}', icon: Icons.event_available_outlined, onTap: () => _pick(end: true), trailing: _ends == null ? null : IconButton(tooltip: 'Effacer la fin', onPressed: () => setState(() { _ends = null; _touched = true; }), icon: const Icon(Icons.close_rounded))),
                SwitchListTile(value: _open, onChanged: (value) => setState(() { _open = value; _touched = true; }), title: const Text('Inscriptions ouvertes')),
              ]),
              const SizedBox(height: Gap.xl),
            ],
            if (widget.type == 'projects') ..._projectFields(),
            Field('Texte', controller: _body, lines: 8, capitalize: TextCapitalization.sentences, helper: 'Une ligne vide sépare deux paragraphes. Commencez une ligne par ## pour un sous-titre.'),
            const SizedBox(height: Gap.s),
            if (online) ActionButton('Enregistrer les modifications', key: const ValueKey('save'), onPressed: _draft)
            else if (_isAdmin) ...[
              ActionButton('Mettre en ligne…', key: const ValueKey('publish'), onPressed: _publish),
              const SizedBox(height: Gap.m),
              ActionButton('Enregistrer le brouillon', key: const ValueKey('draft'), quiet: true, onPressed: _draft),
              if (_status == 'pending') ...[const SizedBox(height: Gap.m), ActionButton('Demander une correction', quiet: true, onPressed: _reject)],
            ] else ...[
              ActionButton('Envoyer à la relecture', key: const ValueKey('submit'), onPressed: _submit),
              const SizedBox(height: Gap.m),
              ActionButton('Enregistrer le brouillon', key: const ValueKey('draft'), quiet: true, onPressed: _draft),
              const SizedBox(height: Gap.m),
              Text('Une personne de l’administration relit avant la mise en ligne.', style: context.t.bodySmall, textAlign: TextAlign.center),
            ],
          ]),
        ),
      ),
    );
  }

  List<Widget> _projectFields() => [
        Field('Domaine', controller: _domain, hint: 'Éducation, environnement…', capitalize: TextCapitalization.sentences, validator: need(2, 'Indiquez un domaine.')),
        Text('Où en est-il ?', style: context.t.titleSmall),
        const SizedBox(height: Gap.s),
        FilterRow(all: null, options: stageLabels, value: _stage, onChanged: (value) => setState(() { _stage = value ?? _stage; _touched = true; })),
        if (_stage == 'ongoing') ...[
          Row(children: [Expanded(child: Text('Avancement', style: context.t.titleSmall)), Text(percent(_progress), style: context.t.titleSmall!.copyWith(color: context.c.action))]),
          Slider(value: _progress, divisions: 20, label: percent(_progress), semanticFormatterCallback: percent, onChanged: (value) => setState(() { _progress = value; _touched = true; })),
          const SizedBox(height: Gap.l),
        ],
        Field('Objectif de collecte en euros (facultatif)', controller: _target, type: TextInputType.number, formatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(7)], helper: 'Les dons confirmés s’ajoutent tout seuls.'),
        Text('Étapes', style: context.t.titleSmall),
        for (final (index, (step, done)) in _steps.indexed)
          Row(key: ObjectKey(step), children: [
            Checkbox(value: done, semanticLabel: 'Étape terminée', onChanged: (value) => setState(() { _steps[index] = (step, value!); _touched = true; })),
            Expanded(child: Padding(padding: const EdgeInsets.symmetric(vertical: Gap.xs), child: TextField(controller: step, onChanged: (_) => _touch(), textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(hintText: 'Étape ${index + 1}')))),
            IconButton(tooltip: 'Retirer l’étape', onPressed: () => setState(() { _steps.removeAt(index); _touched = true; }), icon: const Icon(Icons.close_rounded)),
          ]),
        Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: _steps.length >= 20 ? null : () => setState(() { _steps.add((TextEditingController(), false)); _touched = true; }), icon: const Icon(Icons.add_rounded, size: 20), label: const Text('Ajouter une étape'))),
        const SizedBox(height: Gap.l),
        Field('Bénéficiaires (facultatif)', controller: _schools, lines: 2, helper: 'Un par ligne : écoles, associations…', capitalize: TextCapitalization.words),
      ];
}
