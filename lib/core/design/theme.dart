import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

ThemeData adpTheme(Brightness brightness) {
  final c = brightness == Brightness.light ? AdpPalette.light : AdpPalette.dark;
  TextStyle style(double size, FontWeight weight, double height, {Color? color, double spacing = 0}) =>
      TextStyle(fontFamily: 'Readex Pro', fontSize: size, fontWeight: weight, height: height, letterSpacing: spacing, color: color ?? c.ink);

  final text = TextTheme(
    displaySmall: style(32, FontWeight.w600, 1.15, spacing: -0.8),
    headlineMedium: style(26, FontWeight.w600, 1.2, spacing: -0.5),
    headlineSmall: style(21, FontWeight.w600, 1.25, spacing: -0.3),
    titleLarge: style(18, FontWeight.w600, 1.3, spacing: -0.2),
    titleMedium: style(16, FontWeight.w600, 1.35),
    titleSmall: style(14, FontWeight.w600, 1.35),
    bodyLarge: style(17, FontWeight.w400, 1.6),
    bodyMedium: style(15, FontWeight.w400, 1.5),
    bodySmall: style(13, FontWeight.w400, 1.45, color: c.muted),
    labelLarge: style(16, FontWeight.w600, 1.2),
    labelMedium: style(13, FontWeight.w500, 1.3),
    labelSmall: style(12, FontWeight.w500, 1.3),
  );
  final scheme = ColorScheme.fromSeed(seedColor: c.action, brightness: brightness).copyWith(
    primary: c.action, onPrimary: c.onAction, primaryContainer: c.tint, onPrimaryContainer: c.ink, secondary: c.action, onSecondary: c.onAction, secondaryContainer: c.tint, onSecondaryContainer: c.ink,
    surface: c.canvas, onSurface: c.ink, onSurfaceVariant: c.muted, outline: c.muted, outlineVariant: c.line, error: c.danger, surfaceTint: Colors.transparent,
    surfaceContainerLowest: c.surface, surfaceContainerLow: c.surface, surfaceContainer: c.surface, surfaceContainerHigh: c.surface, surfaceContainerHighest: c.sunken,
  );
  const control = RoundedRectangleBorder(borderRadius: Corner.control);
  OutlineInputBorder field(Color color, [double width = 1]) => OutlineInputBorder(borderRadius: Corner.control, borderSide: BorderSide(color: color, width: width));

  return ThemeData(
    useMaterial3: true, brightness: brightness, colorScheme: scheme, extensions: [c], fontFamily: 'Readex Pro', textTheme: text, scaffoldBackgroundColor: c.canvas,
    splashFactory: InkSparkle.splashFactory, materialTapTargetSize: MaterialTapTargetSize.padded, visualDensity: VisualDensity.standard,
    pageTransitionsTheme: const PageTransitionsTheme(builders: {TargetPlatform.android: PredictiveBackPageTransitionsBuilder(), TargetPlatform.iOS: CupertinoPageTransitionsBuilder()}),
    appBarTheme: AppBarTheme(
      backgroundColor: c.canvas, foregroundColor: c.ink, surfaceTintColor: Colors.transparent, elevation: 0, scrolledUnderElevation: 0, centerTitle: false, titleTextStyle: text.titleLarge,
      systemOverlayStyle: (brightness == Brightness.light ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light).copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: Colors.transparent),
    ),
    dividerTheme: DividerThemeData(color: c.line, thickness: 1, space: 1),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(64, 54), padding: const EdgeInsets.symmetric(horizontal: Gap.xl, vertical: Gap.m), shape: control, textStyle: text.labelLarge, disabledBackgroundColor: c.sunken, disabledForegroundColor: c.muted)),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(minimumSize: const Size(64, 54), padding: const EdgeInsets.symmetric(horizontal: Gap.xl, vertical: Gap.m), shape: control, textStyle: text.labelLarge, foregroundColor: c.ink, side: BorderSide(color: c.line, width: 1.5))),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(minimumSize: const Size(48, 48), shape: control, textStyle: text.titleSmall, foregroundColor: c.action)),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(minimumSize: const Size(48, 48))),
    inputDecorationTheme: InputDecorationTheme(
      filled: true, fillColor: c.surface, contentPadding: const EdgeInsets.symmetric(horizontal: Gap.l, vertical: 17), hintStyle: text.bodyMedium!.copyWith(color: c.muted), labelStyle: text.bodyMedium!.copyWith(color: c.muted),
      helperMaxLines: 3, errorMaxLines: 3, helperStyle: text.bodySmall, errorStyle: text.bodySmall!.copyWith(color: c.danger), prefixIconColor: c.muted, suffixIconColor: c.muted,
      enabledBorder: field(c.line), focusedBorder: field(c.action, 2), errorBorder: field(c.danger), focusedErrorBorder: field(c.danger, 2), disabledBorder: field(c.line), border: field(c.line),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(backgroundColor: c.action, foregroundColor: c.onAction, elevation: 2, highlightElevation: 2, shape: const RoundedRectangleBorder(borderRadius: Corner.control)),
    chipTheme: ChipThemeData(
      backgroundColor: c.surface, selectedColor: c.action, checkmarkColor: c.onAction, showCheckmark: false, side: BorderSide(color: c.line), shape: const StadiumBorder(), padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      labelStyle: text.labelMedium!.copyWith(color: WidgetStateColor.resolveWith((states) => states.contains(WidgetState.selected) ? c.onAction : c.ink)),
    ),
    navigationRailTheme: NavigationRailThemeData(backgroundColor: c.surface, indicatorColor: c.tint, selectedIconTheme: IconThemeData(color: c.action), unselectedIconTheme: IconThemeData(color: c.muted), selectedLabelTextStyle: text.labelSmall, unselectedLabelTextStyle: text.labelSmall!.copyWith(color: c.muted)),
    listTileTheme: ListTileThemeData(iconColor: c.action, textColor: c.ink, titleTextStyle: text.titleMedium, subtitleTextStyle: text.bodySmall, contentPadding: const EdgeInsets.symmetric(horizontal: Gap.l, vertical: 2), minVerticalPadding: 12),
    switchTheme: SwitchThemeData(trackOutlineColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? Colors.transparent : c.muted)),
    segmentedButtonTheme: SegmentedButtonThemeData(style: SegmentedButton.styleFrom(selectedBackgroundColor: c.tint, selectedForegroundColor: c.ink, foregroundColor: c.muted, side: BorderSide(color: c.line), shape: control, textStyle: text.titleSmall, minimumSize: const Size(48, 48))),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: c.surface, surfaceTintColor: Colors.transparent, showDragHandle: true, dragHandleColor: c.line, constraints: const BoxConstraints(maxWidth: contentWidth), shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Corner.large)))),
    dialogTheme: DialogThemeData(backgroundColor: c.surface, surfaceTintColor: Colors.transparent, shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(Corner.large))), titleTextStyle: text.titleLarge, contentTextStyle: text.bodyMedium),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: brightness == Brightness.light ? c.ink : c.tint, contentTextStyle: text.bodyMedium!.copyWith(color: Colors.white), shape: control, insetPadding: const EdgeInsets.all(Gap.l)),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: c.action, linearTrackColor: c.sunken, linearMinHeight: 6),
  );
}
