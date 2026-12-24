import 'dart:ui';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

/// Frosted glass. [amount] goes from nothing (0) to full glass (1). With the
/// phone's high contrast setting it becomes a plain, opaque surface.
class Glass extends StatelessWidget {
  const Glass({super.key, required this.radius, this.amount = 1, required this.child});
  final double radius, amount;
  final Widget child;

  /// Richer colours behind the glass: a plain blur turns grey.
  static const _vivid = ColorFilter.matrix([
    1.394, -.358, -.036, 0, 0, //
    -.106, 1.142, -.036, 0, 0, //
    -.106, -.358, 1.464, 0, 0, //
    0, 0, 0, 1, 0,
  ]);

  static ImageFilter frost(double amount) => ImageFilter.compose(outer: _vivid, inner: ImageFilter.blur(sigmaX: 22 * amount, sigmaY: 22 * amount, tileMode: TileMode.mirror));

  @override
  Widget build(BuildContext context) {
    final c = context.c, isDark = Theme.of(context).brightness == Brightness.dark, solid = MediaQuery.highContrastOf(context);
    final shape = BorderRadius.all(Radius.circular(radius));
    final shine = solid ? c.muted : Colors.white.withValues(alpha: isDark ? .16 : .85);
    Color fill(double alpha) => c.surface.withValues(alpha: (solid ? 1 : alpha) * amount);
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: shape, boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: (isDark ? .45 : .14) * amount), blurRadius: 24, offset: const Offset(0, 6), blurStyle: BlurStyle.outer)]),
      child: ClipRRect(
        borderRadius: shape,
        child: BackdropFilter(
          enabled: amount > 0 && !solid,
          filter: frost(amount),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: shape, border: Border.all(color: shine.withValues(alpha: shine.a * amount)),
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [fill(isDark ? .62 : .66), fill(isDark ? .76 : .8)]),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Spring of the bottom bar when it folds and opens.
SpringSimulation barSpring(AnimationController value, double target) => SpringSimulation(const SpringDescription(mass: 1, stiffness: 300, damping: 30), value.value, target, value.velocity);

/// A page can also move while it is being laid out (rotation, new content). Nothing may be redrawn then: wait for the next frame.
void betweenFrames(State state, VoidCallback act) {
  if (SchedulerBinding.instance.schedulerPhase != SchedulerPhase.persistentCallbacks) return act();
  SchedulerBinding.instance.addPostFrameCallback((_) => state.mounted ? act() : null);
}

/// Decides when the bottom bar folds: after a real movement down the page. It opens
/// again on the way up, at the top and at the very end.
class FoldIntent {
  bool folded = false;
  double _travel = 0;

  /// True when [folded] has just changed.
  bool read(ScrollNotification scroll) {
    final position = scroll.metrics;
    if (scroll is! ScrollUpdateNotification || !isPage(scroll)) return false;
    final delta = scroll.scrollDelta ?? 0, before = folded;
    if (position.pixels <= 24) {
      folded = false;
      _travel = 0;
    } else if (position.extentAfter <= 4) {
      folded = false;
    } else if (!position.outOfRange) {
      _travel = delta.sign == _travel.sign ? _travel + delta : delta;
      if (_travel > 18) folded = true;
      if (_travel < -18) folded = false;
    }
    return folded != before;
  }

  /// A page moving up and down: neither a carousel nor a long text field.
  static bool isPage(ScrollNotification scroll) => scroll.metrics.axis == Axis.vertical && scroll.context?.findAncestorWidgetOfExactType<EditableText>() == null;
}

/// Navigation bar, as on iOS: part of the page at the top, then full-width
/// frosted glass with a hairline once the content slides under it.
/// Use it with `extendBodyBehindAppBar: true`.
class AdpBar extends StatefulWidget implements PreferredSizeWidget {
  const AdpBar({super.key, this.title, this.leading, this.actions = const [], this.bottom, this.large = false, this.onDeep = false});
  final Widget? title, leading;
  final List<Widget> actions;
  final PreferredSizeWidget? bottom;

  /// The page shows its own big [PageTitle]; the small one appears once it has gone.
  final bool large;

  /// The top of the page is dark: the content is white until the glass appears.
  final bool onDeep;
  static const height = 48.0;
  @override
  Size get preferredSize => Size.fromHeight(height + (bottom?.preferredSize.height ?? 0));
  @override
  State<AdpBar> createState() => _AdpBarState();
}

class _AdpBarState extends State<AdpBar> {
  final _pixels = ValueNotifier(0.0);
  ScrollNotificationObserverState? _observer;

  void _onScroll(ScrollNotification scroll) {
    if (FoldIntent.isPage(scroll)) betweenFrames(this, () => _pixels.value = scroll.metrics.pixels.clamp(0, 200));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _observer?.removeListener(_onScroll);
    _observer = ScrollNotificationObserver.maybeOf(context)?..addListener(_onScroll);
  }

  @override
  void dispose() {
    _observer?.removeListener(_onScroll);
    _pixels.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, isDark = Theme.of(context).brightness == Brightness.dark, solid = MediaQuery.highContrastOf(context);
    return ValueListenableBuilder(
      valueListenable: _pixels,
      builder: (context, pixels, _) {
        final glass = (pixels / 16).clamp(0.0, 1.0), shown = widget.large ? ((pixels - 30) / 14).clamp(0.0, 1.0) : 1.0;
        final ink = widget.onDeep ? Color.lerp(Colors.white, c.ink, glass)! : c.ink, tint = widget.onDeep ? Color.lerp(Colors.white, c.action, glass)! : c.action;
        final overlay = (widget.onDeep && glass < .5) || isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark;
        return AnnotatedRegion(
          value: overlay.copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: Colors.transparent),
          child: ClipRect(
            child: BackdropFilter(
              enabled: glass > 0 && !solid, filter: Glass.frost(glass),
              child: DecoratedBox(
                decoration: BoxDecoration(color: c.canvas.withValues(alpha: (solid ? 1 : .74) * glass), border: Border(bottom: BorderSide(color: c.ink.withValues(alpha: .14 * glass), width: .5))),
                child: SafeArea(
                  bottom: false,
                  child: IconTheme.merge(
                    data: IconThemeData(color: ink),
                    child: IconButtonTheme(
                      data: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: tint, minimumSize: const Size(48, 48))),
                      child: Column(children: [
                        Expanded(
                          child: MediaQuery.withClampedTextScaling(
                            maxScaleFactor: 1.3,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              child: NavigationToolbar(
                                leading: widget.leading, middleSpacing: Gap.s,
                                middle: widget.title == null
                                    ? null
                                    : ExcludeSemantics(
                                        excluding: shown == 0,
                                        child: Opacity(opacity: shown, child: Semantics(header: true, child: DefaultTextStyle(style: context.t.titleMedium!.copyWith(color: ink, fontSize: 17, fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis, child: widget.title!))),
                                      ),
                                trailing: widget.actions.isEmpty ? null : Row(mainAxisSize: MainAxisSize.min, children: widget.actions),
                              ),
                            ),
                          ),
                        ),
                        if (widget.bottom != null) widget.bottom!,
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The big title at the top of a main page. It scrolls away and lives on, small, in the bar.
class PageTitle extends StatelessWidget {
  const PageTitle(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(bottom: Gap.l), child: Semantics(header: true, child: Text(text, style: context.t.displaySmall)));
}
