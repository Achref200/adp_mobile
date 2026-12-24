import 'package:adp_mobile/core/design/glass.dart';
import 'package:adp_mobile/app/glass_bar.dart';
import 'package:adp_mobile/core/design/motion.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Glass bar on phones, side rail on tablets.
class AppShell extends StatefulWidget {
  const AppShell(this.shell, {super.key});
  final StatefulNavigationShell shell;
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final _intent = FoldIntent();
  StatefulNavigationShell get shell => widget.shell;
  static const List<GlassTab> _tabs = [
    ('Accueil', Icons.home_outlined, Icons.home_rounded), ('Projets', Icons.spa_outlined, Icons.spa_rounded), ('Actualités', Icons.article_outlined, Icons.article_rounded),
    ('e-Pass', Icons.qr_code_2_rounded, Icons.qr_code_2_rounded), ('Profil', Icons.person_outline_rounded, Icons.person_rounded),
  ];

  void _go(int index) {
    Haptic.tap();
    setState(() => _intent.folded = false);
    shell.goBranch(index, initialLocation: index == shell.currentIndex);
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.sizeOf(context).width >= 720) {
      return Scaffold(
        body: Row(children: [
          SafeArea(right: false, child: NavigationRail(selectedIndex: shell.currentIndex, onDestinationSelected: _go, labelType: NavigationRailLabelType.all, minWidth: 92, groupAlignment: -.8, destinations: [for (final (label, icon, selected) in _tabs) NavigationRailDestination(icon: Icon(icon), selectedIcon: Icon(selected), label: Text(label), padding: const EdgeInsets.symmetric(vertical: 4))])),
          VerticalDivider(color: context.c.line, width: 1),
          Expanded(child: shell),
        ]),
      );
    }
    return Scaffold(
      extendBody: true, // the page continues under the glass
      body: NotificationListener<ScrollNotification>(
        onNotification: (scroll) {
          if (_intent.read(scroll)) betweenFrames(this, () => setState(() {}));
          return false;
        },
        child: shell,
      ),
      bottomNavigationBar: MediaQuery.withClampedTextScaling(maxScaleFactor: 1.2, child: GlassBar(tabs: _tabs, index: shell.currentIndex, onSelect: _go, folded: _intent.folded && !MediaQuery.accessibleNavigationOf(context))),
    );
  }
}
