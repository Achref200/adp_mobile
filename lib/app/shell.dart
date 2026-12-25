import 'package:adp_mobile/core/design/glass.dart';
import 'package:adp_mobile/app/glass_bar.dart';
import 'package:adp_mobile/core/design/motion.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:adp_mobile/state/app_cubits.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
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

  /// One per branch of the router, in its order.
  static const List<GlassTab> _all = [
    ('Accueil', Icons.home_outlined, Icons.home_rounded), ('Projets', Icons.spa_outlined, Icons.spa_rounded), ('Actualités', Icons.article_outlined, Icons.article_rounded),
    ('e-Pass', Icons.qr_code_2_rounded, Icons.qr_code_2_rounded), ('Gérer', Icons.checklist_rounded, Icons.checklist_rounded), ('Profil', Icons.person_outline_rounded, Icons.person_rounded),
  ];
  static const _pass = 3, _manage = 4, _profile = 5;

  /// Last page moved by the finger, per branch.
  final _pages = <int, ScrollableState>{};

  void _go(int branch) {
    Haptic.tap();
    setState(() => _intent.folded = false);
    if (branch == _manage) context.read<OverviewCubit>().load();
    final page = _pages[branch];
    // The current tab again: back to the top of the page.
    if (branch == shell.currentIndex && page != null && page.mounted) {
      context.reduceMotion ? page.position.jumpTo(0) : page.position.animateTo(0, duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic);
    }
    shell.goBranch(branch, initialLocation: branch == shell.currentIndex);
  }

  @override
  Widget build(BuildContext context) {
    // An administrator works here every day: « Gérer » takes the place of the e-Pass, which stays in the profile.
    final isAdmin = context.watch<SessionCubit>().state.user?.isAdmin ?? false;
    final branches = [0, 1, 2, isAdmin ? _manage : _pass, _profile];
    final waiting = isAdmin ? OverviewCubit.waiting(context.watch<OverviewCubit>().state.data) : 0;
    final found = branches.indexOf(shell.currentIndex), index = found < 0 ? branches.length - 1 : found;
    // Android's back gesture returns to the home page before it leaves the app.
    return PopScope(canPop: shell.currentIndex == 0, onPopInvokedWithResult: (left, _) => left ? null : _go(0), child: _frame(context, [for (final branch in branches) _all[branch]], index, (index) => _go(branches[index]), {if (waiting > 0) 3: waiting}));
  }

  Widget _frame(BuildContext context, List<GlassTab> tabs, int index, ValueChanged<int> select, Map<int, int> badges) {
    if (MediaQuery.sizeOf(context).width >= 720) {
      return Scaffold(
        body: Row(children: [
          SafeArea(right: false, child: NavigationRail(selectedIndex: index, onDestinationSelected: select, labelType: NavigationRailLabelType.all, minWidth: 92, groupAlignment: -.8, destinations: [for (final (at, (label, icon, selected)) in tabs.indexed) NavigationRailDestination(icon: Badge(isLabelVisible: badges.containsKey(at), label: Text('${badges[at]}'), child: Icon(icon)), selectedIcon: Icon(selected), label: Text(label), padding: const EdgeInsets.symmetric(vertical: 4))])),
          VerticalDivider(color: context.c.line, width: 1),
          Expanded(child: shell),
        ]),
      );
    }
    return Scaffold(
      extendBody: true, // the page continues under the glass
      body: NotificationListener<ScrollNotification>(
        onNotification: (scroll) {
          final from = scroll.context;
          if (from != null && FoldIntent.isPage(scroll)) if (Scrollable.maybeOf(from) case final page?) _pages[shell.currentIndex] = page;
          if (_intent.read(scroll)) betweenFrames(this, () => setState(() {}));
          return false;
        },
        child: shell,
      ),
      bottomNavigationBar: MediaQuery.withClampedTextScaling(maxScaleFactor: 1.2, child: GlassBar(tabs: tabs, badges: badges, index: index, onSelect: select, folded: _intent.folded && !MediaQuery.accessibleNavigationOf(context))),
    );
  }
}
