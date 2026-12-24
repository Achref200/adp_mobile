import 'dart:math';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:adp_mobile/core/network/api_client.dart';
import 'package:flutter/material.dart';

/// The ADP logo itself, in the colours of the place where it stands. Used large
/// and cropped, as the association's own pattern. Same geometry as assets/brand/source/logo.svg.
class AdpMark extends CustomPainter {
  const AdpMark({required this.from, required this.to, this.center = const Alignment(.8, 0), this.size = 1.5, this.turn = 0, this.ground});
  final Color from, to;

  /// Painted under the logo, when given.
  final Color? ground;
  final Alignment center;

  /// Height of the logo, relative to the shorter side of the box.
  final double size;

  /// Rotation, in radians.
  final double turn;

  static final strand = Path()
    ..moveTo(499, 95)
    ..lineTo(772, 368)
    ..cubicTo(850, 446, 850, 596, 772, 674)
    ..lineTo(611, 830)
    ..lineTo(372, 591)
    ..cubicTo(336, 555, 336, 480, 376, 441)
    ..lineTo(415, 403)
    ..lineTo(462, 451)
    ..lineTo(450, 462)
    ..cubicTo(416, 496, 416, 541, 450, 575)
    ..lineTo(611, 735)
    ..lineTo(704, 642)
    ..cubicTo(768, 578, 768, 458, 704, 394)
    ..lineTo(452, 143)
    ..close();

  @override
  void paint(Canvas canvas, Size box) {
    final middle = center.alongSize(box);
    if (ground != null) canvas.drawRect(Offset.zero & box, Paint()..color = ground!);
    canvas
      ..save()
      ..clipRect(Offset.zero & box)
      ..translate(middle.dx, middle.dy)
      ..rotate(turn)
      ..scale(box.shortestSide * size / 846);
    // The second strand is the first one turned half-way round the centre.
    for (final (angle, colors) in [(0.0, [to, Color.lerp(to, from, .25)!]), (pi, [from, Color.lerp(from, to, .55)!])]) {
      canvas
        ..save()
        ..rotate(angle)
        ..translate(-499, -518)
        ..drawPath(strand, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colors).createShader(const Rect.fromLTRB(345, 95, 831, 830)))
        ..restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(AdpMark old) => old.from != from || old.to != to || old.center != center || old.size != size || old.turn != turn || old.ground != ground;
}

/// A photo in the logo's shape. Without a photo, the ADP pattern takes its
/// place: a drawn cover is honest, a stock picture of somewhere else is not.
class Cover extends StatelessWidget {
  const Cover({super.key, required this.url, required this.seed, this.heroTag, this.aspect = 16 / 10, this.shape = Corner.leaf});
  final String? url;
  final String seed;
  final Object? heroTag;
  final double aspect;
  final BorderRadius shape;

  static const _pairs = [
    (Color(0xFF0B3F48), Color(0xFF1C7C82), Color(0xFFBCDC4E)),
    (Color(0xFFCFE4DF), Color(0xFF6DB7A8), Color(0xFF0B5F69)),
    (Color(0xFF17606A), Color(0xFF0B3F48), Color(0xFF7FD3CB)),
    (Color(0xFFE3EDC4), Color(0xFFA9CB45), Color(0xFF0B5F69)),
  ];

  @override
  Widget build(BuildContext context) {
    final hash = seed.codeUnits.fold(7, (sum, unit) => (sum * 31 + unit) & 0xFFFFFF);
    final (ground, from, to) = _pairs[hash % _pairs.length];
    final drawn = ColoredBox(
      color: ground,
      child: CustomPaint(painter: AdpMark(from: from, to: to, center: Alignment((hash >> 4) % 3 * .5 - .2, (hash >> 7) % 3 * .4 - .4), size: 1.5 + (hash >> 9) % 3 * .3), child: const SizedBox.expand()),
    );
    Widget image = url == null
        ? drawn
        : Image.network(ApiClient.resolve(url!), fit: BoxFit.cover, width: double.infinity, height: double.infinity, cacheWidth: 1200, excludeFromSemantics: true,
            frameBuilder: (_, child, frame, sync) => sync ? child : Stack(fit: StackFit.expand, children: [drawn, AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: const Duration(milliseconds: 220), child: child)]),
            errorBuilder: (_, __, ___) => drawn);
    image = AspectRatio(aspectRatio: aspect, child: ClipRRect(borderRadius: shape, child: image));
    return ExcludeSemantics(child: heroTag == null ? image : Hero(tag: heroTag!, child: image));
  }
}

/// Initials in the logo's shape.
class Initials extends StatelessWidget {
  const Initials(this.name, {super.key, this.size = 44});
  final String name;
  final double size;
  @override
  Widget build(BuildContext context) {
    final letters = name.trim().split(RegExp(r'\s+')).where((word) => word.isNotEmpty).take(2).map((word) => word.characters.first.toUpperCase()).join();
    return ExcludeSemantics(
      child: Container(
        width: size, height: size, alignment: Alignment.center,
        decoration: BoxDecoration(color: context.c.tint, borderRadius: BorderRadius.only(topLeft: const Radius.circular(4), bottomRight: const Radius.circular(4), topRight: Radius.circular(size / 2.4), bottomLeft: Radius.circular(size / 2.4))),
        child: Text(letters, textScaler: TextScaler.noScaling, style: context.t.titleSmall!.copyWith(color: context.c.action, fontSize: size * .34)),
      ),
    );
  }
}
