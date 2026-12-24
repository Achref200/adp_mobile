import 'package:flutter/material.dart';

/// Colours by role. The brand runs from the lime to the deep petrol of the ADP
/// logo: petrol carries actions, lime only ever sits on petrol.
@immutable
class AdpPalette extends ThemeExtension<AdpPalette> {
  const AdpPalette({
    required this.canvas, required this.surface, required this.sunken, required this.ink, required this.muted, required this.line,
    required this.action, required this.onAction, required this.tint, required this.deep, required this.lime, required this.danger, required this.dangerTint, required this.warnInk, required this.warnTint,
  });

  /// Page background, cards, and recessed areas such as fields.
  final Color canvas, surface, sunken;
  final Color ink, muted, line;

  /// Buttons, links and the current selection.
  final Color action, onAction;

  /// Quiet background of the same family as [action].
  final Color tint;

  /// The dark brand surface (pass, home header) and its accent.
  final Color deep, lime;
  final Color danger, dangerTint, warnInk, warnTint;

  static const light = AdpPalette(
    canvas: Color(0xFFF6F8F5), surface: Color(0xFFFFFFFF), sunken: Color(0xFFECF1EE), ink: Color(0xFF0A2A30), muted: Color(0xFF4B6468), line: Color(0xFFDCE5E1),
    action: Color(0xFF0B5F69), onAction: Color(0xFFFFFFFF), tint: Color(0xFFDDEEEC), deep: Color(0xFF0B3F48), lime: Color(0xFFBCDC4E),
    danger: Color(0xFFB3261E), dangerTint: Color(0xFFFBE9E7), warnInk: Color(0xFF7A4A00), warnTint: Color(0xFFFFF0D2),
  );
  static const dark = AdpPalette(
    canvas: Color(0xFF07191D), surface: Color(0xFF0E262B), sunken: Color(0xFF15343A), ink: Color(0xFFEAF3F1), muted: Color(0xFFA0B8BA), line: Color(0xFF21434A),
    action: Color(0xFF7FD3CB), onAction: Color(0xFF05262B), tint: Color(0xFF173F45), deep: Color(0xFF0F4751), lime: Color(0xFFBCDC4E),
    danger: Color(0xFFFFB4AB), dangerTint: Color(0xFF45201E), warnInk: Color(0xFFFFD58A), warnTint: Color(0xFF3B2D10),
  );

  @override
  AdpPalette copyWith() => this;

  @override
  AdpPalette lerp(AdpPalette? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return AdpPalette(
      canvas: mix(canvas, other.canvas), surface: mix(surface, other.surface), sunken: mix(sunken, other.sunken), ink: mix(ink, other.ink), muted: mix(muted, other.muted), line: mix(line, other.line),
      action: mix(action, other.action), onAction: mix(onAction, other.onAction), tint: mix(tint, other.tint), deep: mix(deep, other.deep), lime: mix(lime, other.lime),
      danger: mix(danger, other.danger), dangerTint: mix(dangerTint, other.dangerTint), warnInk: mix(warnInk, other.warnInk), warnTint: mix(warnTint, other.warnTint),
    );
  }
}

/// The only spacing steps used in the app.
abstract final class Gap {
  static const xs = 4.0, s = 8.0, m = 12.0, l = 16.0, xl = 24.0, xxl = 36.0;

  /// Distance between the content and the edge of the screen.
  static const page = 20.0;
}

/// Three radii, plus the shape of the logo: two opposite corners are wide open.
abstract final class Corner {
  static const small = 8.0, medium = 14.0, large = 28.0;
  static const control = BorderRadius.all(Radius.circular(medium));
  static const leaf = BorderRadius.only(topLeft: Radius.circular(small), topRight: Radius.circular(large), bottomLeft: Radius.circular(large), bottomRight: Radius.circular(small));
}

/// Widest a column of reading or form content becomes, on tablets and on the web.
const double contentWidth = 640;

extension AdpContext on BuildContext {
  AdpPalette get c => Theme.of(this).extension<AdpPalette>()!;
  TextTheme get t => Theme.of(this).textTheme;
  bool get reduceMotion => MediaQuery.disableAnimationsOf(this);
}
