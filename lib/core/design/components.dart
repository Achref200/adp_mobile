import 'package:adp_mobile/core/design/cover.dart';
import 'package:adp_mobile/core/design/motion.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:adp_mobile/core/network/api_client.dart';
import 'package:adp_mobile/state/load_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

/// Scrolling page with the standard margins, kept to a readable width on tablets.
class PageList extends StatelessWidget {
  const PageList({super.key, required this.children, this.onRefresh, this.top = Gap.s, this.controller});
  final List<Widget> children;
  final Future<void> Function()? onRefresh;
  final double top;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final list = LayoutBuilder(builder: (context, box) {
      final side = ((box.maxWidth - contentWidth) / 2).clamp(Gap.page, double.infinity);
      return ListView(
        controller: controller, physics: const AlwaysScrollableScrollPhysics(), keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.fromLTRB(side, top + MediaQuery.paddingOf(context).top, side, Gap.xxl + MediaQuery.paddingOf(context).bottom), children: children,
      );
    });
    return onRefresh == null ? list : RefreshIndicator(onRefresh: onRefresh!, color: context.c.action, edgeOffset: MediaQuery.paddingOf(context).top, child: list);
  }
}

/// Main action. While it works it keeps its size, shows progress and ignores further taps.
class ActionButton extends StatefulWidget {
  const ActionButton(this.label, {super.key, required this.onPressed, this.quiet = false, this.danger = false, this.icon});
  final String label;
  final Future<void> Function()? onPressed;
  final bool quiet, danger;
  final IconData? icon;
  @override
  State<ActionButton> createState() => ActionButtonState();
}

class ActionButtonState extends State<ActionButton> {
  bool _busy = false;

  /// Also called by the keyboard's « Terminé » key on the last field of a form.
  Future<void> press() async {
    if (_busy || widget.onPressed == null) return;
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } on ApiException catch (error) {
      if (mounted) say(context, error.message, isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
      if (widget.icon != null) ...[Icon(widget.icon, size: 20), const SizedBox(width: 10)],
      Flexible(child: Text(widget.label, textAlign: TextAlign.center)),
    ]);
    final child = Stack(alignment: Alignment.center, children: [
      Opacity(opacity: _busy ? 0 : 1, child: label),
      if (_busy) SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: widget.quiet ? context.c.action : context.c.onAction, semanticsLabel: 'En cours')),
    ]);
    final action = widget.onPressed == null ? null : press;
    return SizedBox(
      width: double.infinity,
      child: widget.quiet
          ? OutlinedButton(onPressed: action, style: widget.danger ? OutlinedButton.styleFrom(foregroundColor: context.c.danger) : null, child: child)
          : FilledButton(onPressed: action, style: widget.danger ? FilledButton.styleFrom(backgroundColor: context.c.danger, foregroundColor: Theme.of(context).brightness == Brightness.light ? Colors.white : const Color(0xFF5A0F0A)) : null, child: child),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: Gap.xxl, bottom: Gap.m),
        child: Row(children: [
          Expanded(child: Semantics(header: true, child: Text(title, style: context.t.headlineSmall))),
          if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
        ]),
      );
}

/// A few choices side by side, one of them on.
class Segments<T> extends StatelessWidget {
  const Segments({super.key, required this.options, required this.value, required this.onChanged});
  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onChanged;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4), decoration: BoxDecoration(color: context.c.sunken, borderRadius: Corner.control),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final MapEntry(key: option, value: label) in options.entries)
              Expanded(child: _segment(context, option, label, option == value)),
          ]),
        ),
      );

  Widget _segment(BuildContext context, T option, String label, bool on) => Pressable(
        label: label, selected: on, onTap: () => on ? null : onChanged(option),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44), alignment: Alignment.center, padding: const EdgeInsets.symmetric(horizontal: Gap.s, vertical: Gap.s),
          // In the dark, what is raised is lighter.
          decoration: BoxDecoration(color: on ? (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF2F5C64) : context.c.surface) : null, borderRadius: const BorderRadius.all(Radius.circular(10)), boxShadow: [if (on) BoxShadow(color: Colors.black.withValues(alpha: .08), blurRadius: 6, offset: const Offset(0, 1))]),
          child: Text(label, textAlign: TextAlign.center, style: context.t.titleSmall!.copyWith(color: on ? context.c.ink : context.c.muted)),
        ),
      );
}

/// Rows that belong together, in one frame, separated by hairlines.
class Group extends StatelessWidget {
  const Group({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Material(
        color: context.c.surface, clipBehavior: Clip.antiAlias, shape: RoundedRectangleBorder(borderRadius: Corner.control, side: BorderSide(color: context.c.line)),
        child: Column(mainAxisSize: MainAxisSize.min, children: [for (final (index, child) in children.indexed) ...[if (index > 0) const Divider(), child]]),
      );
}

class ActionRow extends StatelessWidget {
  const ActionRow(this.title, {super.key, this.detail, this.icon, this.onTap, this.trailing, this.danger = false});
  final String title;
  final String? detail;
  final IconData? icon;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool danger;
  @override
  Widget build(BuildContext context) => ListTile(
        onTap: onTap, leading: icon == null ? null : Icon(icon, color: danger ? context.c.danger : null),
        title: Text(title, style: danger ? TextStyle(color: context.c.danger) : null), subtitle: detail == null ? null : Text(detail!),
        trailing: trailing ?? (onTap == null ? null : Icon(Icons.chevron_right_rounded, color: context.c.muted)),
      );
}

enum Tone { calm, good, warn, bad }

/// A message that stays on the page.
class Note extends StatelessWidget {
  const Note(this.text, {super.key, this.title, this.tone = Tone.calm, this.icon, this.action, this.onAction});
  final String text;
  final String? title, action;
  final Tone tone;
  final IconData? icon;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) {
    final (ground, ink) = switch (tone) { Tone.calm || Tone.good => (context.c.tint, context.c.ink), Tone.warn => (context.c.warnTint, context.c.warnInk), Tone.bad => (context.c.dangerTint, context.c.danger) };
    return Semantics(
      liveRegion: tone == Tone.bad,
      child: Container(
        padding: const EdgeInsets.all(Gap.l), decoration: BoxDecoration(color: ground, borderRadius: Corner.control),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon ?? switch (tone) { Tone.good => Icons.check_circle_outline_rounded, Tone.warn => Icons.schedule_rounded, Tone.bad => Icons.error_outline_rounded, _ => Icons.info_outline_rounded }, color: ink, size: 22),
          const SizedBox(width: Gap.m),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (title != null) Padding(padding: const EdgeInsets.only(bottom: 2), child: Text(title!, style: context.t.titleMedium!.copyWith(color: ink))),
              Text(text, style: context.t.bodyMedium!.copyWith(color: ink)),
              if (action != null) Transform.translate(offset: const Offset(-12, 6), child: TextButton(onPressed: onAction, style: TextButton.styleFrom(foregroundColor: ink), child: Text(action!, style: const TextStyle(decoration: TextDecoration.underline)))),
            ]),
          ),
        ]),
      ),
    );
  }
}

class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.tone = Tone.calm});
  final String text;
  final Tone tone;
  @override
  Widget build(BuildContext context) {
    final (ground, ink) = switch (tone) { Tone.calm => (context.c.sunken, context.c.ink), Tone.good => (context.c.tint, context.c.action), Tone.warn => (context.c.warnTint, context.c.warnInk), Tone.bad => (context.c.dangerTint, context.c.danger) };
    return Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4), decoration: BoxDecoration(color: ground, borderRadius: BorderRadius.circular(Corner.small)), child: Text(text, style: context.t.labelSmall!.copyWith(color: ink)));
  }
}

/// Says why a page is empty and what to do about it.
class Blank extends StatelessWidget {
  const Blank({super.key, required this.title, required this.text, this.action, this.onAction});
  final String title, text;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 48, horizontal: Gap.s),
        child: Column(children: [
          ExcludeSemantics(child: SizedBox.square(dimension: 84, child: CustomPaint(painter: AdpMark(from: context.c.tint, to: context.c.action, center: Alignment.center, size: .9)))),
          const SizedBox(height: Gap.l),
          Text(title, style: context.t.titleLarge, textAlign: TextAlign.center),
          const SizedBox(height: Gap.s),
          Text(text, style: context.t.bodyMedium!.copyWith(color: context.c.muted), textAlign: TextAlign.center),
          if (action != null) ...[const SizedBox(height: Gap.l), OutlinedButton(onPressed: onAction, child: Text(action!))],
        ]),
      );
}

/// Quiet placeholder with the size of what is coming.
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.height = 88, this.count = 4});
  final double height;
  final int count;
  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    context.reduceMotion ? _pulse.stop() : _pulse.repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Chargement',
        child: FadeTransition(
          opacity: Tween(begin: 1.0, end: .5).animate(_pulse),
          child: Column(children: [for (var i = 0; i < widget.count; i++) Container(height: widget.height, margin: const EdgeInsets.only(bottom: Gap.m), decoration: BoxDecoration(color: context.c.sunken, borderRadius: Corner.control))]),
        ),
      );
}

/// Shows loading, failure, emptiness or the content. Old content stays visible while newer content loads.
class LoadView<T> extends StatelessWidget {
  const LoadView(this.state, {super.key, required this.retry, required this.builder, this.skeleton = const Skeleton(), this.empty, this.isEmpty});
  final Loaded<T> state;
  final VoidCallback retry;
  final Widget Function(T data) builder;
  final Widget skeleton;
  final Widget? empty;
  final bool Function(T data)? isEmpty;

  @override
  Widget build(BuildContext context) {
    final data = state.data;
    if (data == null) {
      if (state.error == null) return skeleton;
      return Blank(title: state.error!.offline ? 'Pas de connexion' : 'Chargement impossible', text: state.error!.message, action: 'Réessayer', onAction: retry);
    }
    final empty = this.empty != null && (isEmpty?.call(data) ?? (data is List && data.isEmpty));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (state.error != null) Padding(padding: const EdgeInsets.only(bottom: Gap.m), child: Note('Vous voyez la dernière version enregistrée.', icon: Icons.cloud_off_rounded, action: 'Réessayer', onAction: retry)),
      empty ? this.empty! : builder(data),
    ]);
  }
}

class Field extends StatelessWidget {
  const Field(this.label, {super.key, required this.controller, this.hint, this.helper, this.lines = 1, this.type, this.autofill, this.validator, this.formatters, this.action = TextInputAction.next, this.onSubmitted, this.onChanged, this.capitalize = TextCapitalization.none, this.suffix, this.maxLength});
  final String label;
  final TextEditingController controller;
  final String? hint, helper;
  final int lines;
  final int? maxLength;
  final TextInputType? type;
  final List<String>? autofill;
  final String? Function(String value)? validator;
  final List<TextInputFormatter>? formatters;
  final TextInputAction action;
  final VoidCallback? onSubmitted;
  final ValueChanged<String>? onChanged;
  final TextCapitalization capitalize;
  final Widget? suffix;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: Gap.l),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ExcludeSemantics(child: Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(label, style: context.t.titleSmall))),
          Semantics(
            label: label,
            child: TextFormField(
              controller: controller, minLines: lines, maxLines: lines == 1 ? 1 : 14, maxLength: maxLength, keyboardType: lines > 1 ? TextInputType.multiline : type, textInputAction: lines > 1 ? TextInputAction.newline : action,
              autofillHints: autofill, inputFormatters: formatters, textCapitalization: capitalize, autocorrect: type != TextInputType.emailAddress, onChanged: onChanged, onFieldSubmitted: (_) => onSubmitted?.call(),
              autovalidateMode: AutovalidateMode.onUnfocus, validator: validator == null ? null : (value) => validator!(value?.trim() ?? ''),
              decoration: InputDecoration(hintText: hint, helperText: helper, suffixIcon: suffix),
            ),
          ),
        ]),
      );
}

class PasswordField extends StatefulWidget {
  const PasswordField(this.label, {super.key, required this.controller, this.isNew = false, this.onSubmitted});
  final String label;
  final TextEditingController controller;
  final bool isNew;
  final VoidCallback? onSubmitted;
  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _hidden = true;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: Gap.l),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ExcludeSemantics(child: Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(widget.label, style: context.t.titleSmall))),
          Semantics(
            label: widget.label,
            child: TextFormField(
              controller: widget.controller, obscureText: _hidden, enableSuggestions: false, autocorrect: false, autofillHints: [widget.isNew ? AutofillHints.newPassword : AutofillHints.password],
              textInputAction: TextInputAction.done, onFieldSubmitted: (_) => widget.onSubmitted?.call(), autovalidateMode: AutovalidateMode.onUnfocus,
              validator: (value) => (value ?? '').isEmpty ? 'Entrez votre mot de passe.' : widget.isNew && value!.length < 10 ? 'Au moins 10 caractères.' : null,
              decoration: InputDecoration(helperText: widget.isNew ? 'Au moins 10 caractères. Une phrase courte est facile à retenir.' : null, suffixIcon: IconButton(tooltip: _hidden ? 'Afficher le mot de passe' : 'Masquer le mot de passe', onPressed: () => setState(() => _hidden = !_hidden), icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined))),
            ),
          ),
        ]),
      );
}

String? needEmail(String value) => RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(value) ? null : 'Entrez une adresse e-mail complète.';
String? Function(String) need(int length, String message) => (value) => value.length < length ? message : null;

/// Short confirmation at the bottom of the screen.
void say(BuildContext context, String message, {bool isError = false}) {
  isError ? Haptic.error() : Haptic.success();
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), duration: Duration(seconds: isError ? 6 : 3)));
}

/// Asks before something that cannot be undone. The button names what will happen.
Future<bool> confirm(BuildContext context, {required String title, required String text, required String action, bool danger = false}) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(title), content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Annuler')),
          TextButton(onPressed: () => Navigator.pop(dialog, true), style: danger ? TextButton.styleFrom(foregroundColor: dialog.c.danger) : null, child: Text(action)),
        ],
      ),
    ) ??
    false;

/// Bottom sheet that follows the keyboard.
Future<T?> openSheet<T>(BuildContext context, {required String title, required Widget Function(BuildContext) builder}) => showModalBottomSheet<T>(
      context: context, isScrollControlled: true, useSafeArea: true,
      builder: (sheet) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.xl + MediaQuery.viewInsetsOf(sheet).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [Semantics(header: true, child: Text(title, style: sheet.t.headlineSmall)), const SizedBox(height: Gap.l), builder(sheet)]),
      ),
    );

/// Asks for a sentence: the reason of a refusal, of a report…
Future<String?> askText(BuildContext context, {required String title, required String label, required String action, String? helper, bool danger = false}) {
  final text = TextEditingController();
  final form = GlobalKey<FormState>();
  return openSheet<String>(context, title: title, builder: (sheet) => Form(
        key: form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Field(label, controller: text, lines: 3, helper: helper, validator: need(3, 'Écrivez quelques mots.')),
          ActionButton(action, danger: danger, onPressed: () async { if (form.currentState!.validate()) Navigator.pop(sheet, text.text.trim()); }),
        ]),
      ));
}

/// For actions that are not behind an [ActionButton]: says what happened, or why not.
Future<bool> attempt(BuildContext context, Future<void> Function() action, {String? done}) async {
  try {
    await action();
    if (context.mounted && done != null) say(context, done);
    return true;
  } on ApiException catch (error) {
    if (context.mounted) say(context, error.message, isError: true);
    return false;
  }
}

/// Goes back, or to the home page when this page was opened from a link.
class CloseTo extends StatelessWidget {
  const CloseTo({super.key, this.path = '/home'});
  final String path;
  @override
  Widget build(BuildContext context) => context.canPop() ? IconButton(tooltip: 'Retour', icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 21), onPressed: () => Navigator.maybePop(context)) : IconButton(tooltip: 'Fermer', icon: const Icon(Icons.close_rounded), onPressed: () => context.go(path));
}
