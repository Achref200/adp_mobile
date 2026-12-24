import 'package:adp_mobile/core/design/appearance.dart';
import 'package:adp_mobile/core/design/glass.dart';
import 'package:adp_mobile/core/design/components.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:adp_mobile/core/platform/google_auth.dart';
import 'package:adp_mobile/core/platform/push.dart';
import 'package:adp_mobile/core/storage/cache.dart';
import 'package:adp_mobile/data/adp_api.dart';
import 'package:adp_mobile/state/app_cubits.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  Map<String, bool>? _kinds;
  bool _allowed = false;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    final kinds = await Push.preferences(), allowed = await Push.allowed();
    if (mounted) setState(() { _kinds = kinds; _allowed = allowed; });
  }

  Future<void> _set(String kind, bool value) async {
    setState(() => _kinds![kind] = value);
    await Cache.write('push_preferences', _kinds);
    if (mounted) await Push.sync(context.read<AdpApi>());
  }

  Future<void> _password() async {
    final current = TextEditingController(), next = TextEditingController(), form = GlobalKey<FormState>();
    final api = context.read<AdpApi>();
    final done = await openSheet<bool>(context, title: 'Changer de mot de passe', builder: (sheet) => Form(
          key: form,
          child: Column(children: [
            PasswordField('Mot de passe actuel', controller: current),
            PasswordField('Nouveau mot de passe', controller: next, isNew: true),
            ActionButton('Changer', onPressed: () async {
              if (!form.currentState!.validate()) return;
              await api.changePassword(current.text, next.text);
              if (sheet.mounted) Navigator.pop(sheet, true);
            }),
            const SizedBox(height: Gap.m),
            Text('Vos autres appareils seront déconnectés.', style: sheet.t.bodySmall),
          ]),
        ));
    if (done == true && mounted) say(context, 'Mot de passe changé');
  }

  Future<void> _export() => attempt(context, () async => Clipboard.setData(ClipboardData(text: await context.read<AdpApi>().exportMe())), done: 'Vos données sont copiées. Collez-les où vous voulez.');

  Future<void> _signOut() async {
    final session = context.read<SessionCubit>(), router = GoRouter.of(context);
    await GoogleAuth.forget();
    await session.signOut();
    router.go('/home');
  }

  Future<void> _delete() async {
    final sure = await confirm(context, title: 'Supprimer votre compte ?', text: 'Votre profil, votre fiche d’annuaire, vos contacts et votre e-Pass sont effacés tout de suite, sans retour possible. Les paiements restent dans la comptabilité de l’association, sans votre nom.', action: 'Supprimer définitivement', danger: true);
    if (!sure || !mounted) return;
    final session = context.read<SessionCubit>(), router = GoRouter.of(context);
    await attempt(context, () async {
      await GoogleAuth.forget();
      await session.deleteAccount();
      router.go('/home');
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        extendBodyBehindAppBar: true, appBar: AdpBar(leading: const CloseTo(), title: const Text('Réglages')),
        body: PageList(children: [
          Text('Apparence', style: context.t.headlineSmall),
          const SizedBox(height: Gap.m),
          ValueListenableBuilder(
            valueListenable: Appearance.mode,
            builder: (_, mode, __) => MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3, child: Segments(options: Appearance.labels, value: mode, onChanged: Appearance.choose)),
          ),
          const SizedBox(height: Gap.s),
          Text('Automatique suit le réglage de votre téléphone.', style: context.t.bodySmall),
          const SizedBox(height: Gap.xl),
          if (Push.available && _kinds != null) ...[
            Text('Notifications', style: context.t.headlineSmall),
            const SizedBox(height: Gap.m),
            if (!_allowed)
              Note('Elles sont coupées sur ce téléphone.', action: 'Les activer', onAction: () async {
                final allowed = await Push.ask(context.read<AdpApi>());
                if (!context.mounted) return;
                setState(() => _allowed = allowed);
                if (!allowed) say(context, 'Autorisez ADP dans les réglages du téléphone.', isError: true);
              })
            else
              Group(children: [for (final MapEntry(:key, value: (title, detail)) in noticeKinds.entries) SwitchListTile(value: _kinds![key]!, onChanged: (value) => _set(key, value), title: Text(title), subtitle: Text(detail))]),
            const SizedBox(height: Gap.xl),
          ],
          Text('Compte et données', style: context.t.headlineSmall),
          const SizedBox(height: Gap.m),
          Group(children: [
            ActionRow('Changer de mot de passe', icon: Icons.lock_outline_rounded, onTap: _password),
            ActionRow('Copier mes données', detail: 'Tout ce qu’ADP garde sur vous', icon: Icons.file_copy_outlined, onTap: _export),
            ActionRow('Se déconnecter', icon: Icons.logout_rounded, onTap: _signOut),
          ]),
          const SizedBox(height: Gap.xl),
          Group(children: [ActionRow('Supprimer mon compte', detail: 'Immédiat et définitif', icon: Icons.delete_outline_rounded, danger: true, onTap: _delete)]),
        ]),
      );
}
