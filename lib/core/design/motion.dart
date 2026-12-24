import 'package:adp_mobile/core/design/tokens.dart';
import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

/// Shrinks slightly under the finger and springs back from wherever it is, so a
/// quick second tap never jumps. The tap itself is announced to screen readers.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.onTap, required this.child, this.label, this.selected});
  final VoidCallback? onTap;
  final Widget child;
  final String? label;
  final bool? selected;
  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> with SingleTickerProviderStateMixin {
  late final _scale = AnimationController.unbounded(vsync: this, value: 1);
  bool _focused = false;

  void _to(double target) {
    if (context.reduceMotion) return;
    _scale.animateWith(SpringSimulation(const SpringDescription(mass: 1, stiffness: 520, damping: 30), _scale.value, target, _scale.velocity));
  }

  @override
  void dispose() {
    _scale.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        button: widget.onTap != null, label: widget.label, selected: widget.selected, excludeSemantics: widget.label != null, onTap: widget.onTap,
        child: FocusableActionDetector(
          enabled: widget.onTap != null, mouseCursor: widget.onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
          onShowFocusHighlight: (value) => setState(() => _focused = value),
          actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onTap?.call())},
          child: GestureDetector(
            behavior: HitTestBehavior.opaque, onTap: widget.onTap, onTapDown: (_) => _to(.97), onTapUp: (_) => _to(1), onTapCancel: () => _to(1),
            child: ScaleTransition(
              scale: _scale,
              child: DecoratedBox(position: DecorationPosition.foreground, decoration: BoxDecoration(borderRadius: Corner.control, border: _focused ? Border.all(color: context.c.action, width: 2) : null), child: widget.child),
            ),
          ),
        ),
      );
}

/// Content that has just loaded fades in and rises a little, one item after the other.
class Reveal extends StatefulWidget {
  const Reveal({super.key, this.index = 0, required this.child});
  final int index;
  final Widget child;
  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  late final int _delay = widget.index.clamp(0, 6) * 45;
  late final _run = AnimationController(vsync: this, duration: Duration(milliseconds: 260 + _delay))..forward();
  late final _curve = CurvedAnimation(parent: _run, curve: Interval(_delay / (260 + _delay), 1, curve: Curves.easeOutCubic));
  late final _offset = Tween(begin: const Offset(0, .04), end: Offset.zero).animate(_curve);

  @override
  void dispose() {
    _curve.dispose();
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(opacity: _curve, child: context.reduceMotion ? widget.child : SlideTransition(position: _offset, child: widget.child));
}

/// Digits roll like a counter when the number changes.
class RollingNumber extends StatelessWidget {
  const RollingNumber(this.value, {super.key, required this.style});
  final int value;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final digits = '$value';
    if (context.reduceMotion) return Text(digits, style: style);
    final height = MediaQuery.textScalerOf(context).scale(style.fontSize!) * style.height!;
    return Semantics(
      label: digits, excludeSemantics: true,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (final (index, digit) in digits.split('').indexed)
          TweenAnimationBuilder<double>(
            key: ValueKey(digits.length - index), tween: Tween(begin: 0, end: double.parse(digit)), duration: Duration(milliseconds: 520 + index * 90), curve: Curves.easeOutCubic,
            builder: (_, position, __) => ClipRect(
              child: SizedBox(
                height: height,
                child: Stack(alignment: Alignment.center, children: [
                  Opacity(opacity: 0, child: Text('0', style: style)),
                  for (var n = position.floor(); n <= position.ceil(); n++) Transform.translate(offset: Offset(0, (n - position) * height), child: Text('$n', style: style)),
                ]),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Lets a mouse swipe what a finger swipes: on a computer Flutter only offers the wheel.
class Swipeable extends StatelessWidget {
  const Swipeable({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => ScrollConfiguration(behavior: ScrollConfiguration.of(context).copyWith(dragDevices: PointerDeviceKind.values.toSet(), scrollbars: false), child: child);
}

/// One vibration per event, never more.
abstract final class Haptic {
  static void tap() => HapticFeedback.selectionClick();
  static void success() => HapticFeedback.mediumImpact();
  static void error() => HapticFeedback.heavyImpact();
}
