import 'dart:ui';
import 'package:adp_mobile/core/design/glass.dart';
import 'package:adp_mobile/core/design/motion.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

typedef GlassTab = (String label, IconData icon, IconData selected);

/// Floating glass tab bar. A lens marks the current tab, springs to the next one
/// and can be dragged. When [folded], the bar shrinks to its icons: every tab
/// stays one tap away. Its slot keeps its height, so the page never jumps.
class GlassBar extends StatefulWidget {
  const GlassBar({super.key, required this.tabs, required this.index, required this.onSelect, this.folded = false, this.badges = const {}});
  final List<GlassTab> tabs;
  final int index;
  final ValueChanged<int> onSelect;
  final bool folded;

  /// Things waiting, by position of the tab.
  final Map<int, int> badges;
  @override
  State<GlassBar> createState() => _GlassBarState();
}

class _GlassBarState extends State<GlassBar> with TickerProviderStateMixin {
  static const _open = 64.0, _small = 50.0, _inset = 5.0;

  /// Position of the lens, counted in tabs.
  late final _lens = AnimationController.unbounded(vsync: this, value: widget.index.toDouble());

  /// 0 open, 1 folded.
  late final _fold = AnimationController.unbounded(vsync: this, value: widget.folded ? 1 : 0);
  bool _dragging = false;

  void _springTo(int index, [double velocity = 0]) {
    if (context.reduceMotion) {
      _lens.value = index.toDouble();
      return;
    }
    _lens.animateWith(SpringSimulation(const SpringDescription(mass: 1, stiffness: 340, damping: 29), _lens.value, index.toDouble(), velocity == 0 ? _lens.velocity : velocity));
  }

  void _endDrag(double velocity) {
    _dragging = false;
    final index = (_lens.value + velocity * .12).round().clamp(0, widget.tabs.length - 1);
    _springTo(index, velocity);
    if (index != widget.index) widget.onSelect(index);
  }

  @override
  void didUpdateWidget(GlassBar old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index && !_dragging) _springTo(widget.index);
    if (old.folded != widget.folded) {
      final target = widget.folded ? 1.0 : 0.0;
      context.reduceMotion ? _fold.value = target : _fold.animateWith(barSpring(_fold, target));
    }
  }

  @override
  void dispose() {
    _lens.dispose();
    _fold.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, safe = MediaQuery.viewPaddingOf(context).bottom;
    final below = safe > 0 ? (safe - 8).clamp(Gap.m, 40.0) : Gap.m;
    final full = MediaQuery.sizeOf(context).width - Gap.l * 2, tight = (widget.tabs.length * 56.0).clamp(0.0, full);
    return SizedBox(
      height: Gap.m + _open + below,
      child: Stack(children: [
        // The page fades out under the bar instead of being cut by the screen edge.
        Positioned.fill(child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [c.canvas.withValues(alpha: 0), c.canvas.withValues(alpha: .8)]))))),
        Positioned(
          left: 0, right: 0, bottom: below,
          child: AnimatedBuilder(
            animation: _fold,
            builder: (context, _) {
              final fold = _fold.value.clamp(0.0, 1.0), height = lerpDouble(_open, _small, _fold.value)!;
              return Center(
                heightFactor: 1,
                child: SizedBox(
                  width: lerpDouble(full, tight, _fold.value)!.clamp(0, full), height: height,
                  child: Glass(radius: height / 2, child: Padding(padding: const EdgeInsets.all(_inset), child: LayoutBuilder(builder: (context, box) => _tabs(context, box.maxWidth / widget.tabs.length, fold, height)))),
                ),
              );
            },
          ),
        ),
      ]),
    );
  }

  Widget _tabs(BuildContext context, double width, double fold, double height) {
    final c = context.c, isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onHorizontalDragStart: (_) => _dragging = true,
      onHorizontalDragUpdate: (drag) => _lens.value = (_lens.value + drag.delta.dx / width).clamp(0, widget.tabs.length - 1),
      onHorizontalDragEnd: (drag) => _endDrag((drag.primaryVelocity ?? 0) / width),
      onHorizontalDragCancel: () => _dragging = false,
      child: Stack(children: [
        AnimatedBuilder(
          animation: _lens,
          // The lens stretches with its own speed, like a drop.
          builder: (_, child) => Transform.translate(offset: Offset(_lens.value * width, 0), child: Transform.scale(scaleX: 1 + (_lens.velocity.abs() * .012).clamp(0, .16), scaleY: 1 - (_lens.velocity.abs() * .006).clamp(0, .08), child: child)),
          child: SizedBox(
            width: width, height: double.infinity,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.all(Radius.circular(height / 2 - _inset)),
                color: c.action.withValues(alpha: isDark ? .2 : .13), border: Border.all(color: Colors.white.withValues(alpha: isDark ? .12 : .55)),
              ),
            ),
          ),
        ),
        Row(children: [
          for (final (index, (label, icon, selected)) in widget.tabs.indexed)
            Expanded(
              child: Pressable(
                label: widget.badges[index] == null ? label : '$label, ${widget.badges[index]} en attente', selected: index == widget.index, onTap: () => widget.onSelect(index),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Badge(isLabelVisible: widget.badges.containsKey(index), label: Text('${widget.badges[index]}'), backgroundColor: c.action, textColor: c.onAction, offset: const Offset(11, -5), child: Icon(index == widget.index ? selected : icon, size: 24, color: index == widget.index ? c.action : c.ink)),
                  ClipRect(
                    child: Align(
                      heightFactor: 1 - fold,
                      child: Opacity(
                        opacity: (1 - fold * 1.8).clamp(0, 1),
                        child: Padding(padding: const EdgeInsets.only(top: 2), child: FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1, style: context.t.labelSmall!.copyWith(height: 1.2, color: index == widget.index ? c.action : c.ink, fontWeight: index == widget.index ? FontWeight.w600 : FontWeight.w500)))),
                      ),
                    ),
                  ),
                ]),
              ),
            ),
        ]),
      ]),
    );
  }
}
