import 'package:adp_mobile/core/storage/cache.dart';
import 'package:flutter/material.dart';

/// Light, dark, or whatever the phone says. Kept on this device, signed in or not.
abstract final class Appearance {
  static const labels = {ThemeMode.system: 'Automatique', ThemeMode.light: 'Clair', ThemeMode.dark: 'Sombre'};
  static final mode = ValueNotifier(ThemeMode.system);

  static Future<void> load() async {
    final saved = await Cache.read('appearance');
    mode.value = ThemeMode.values.firstWhere((mode) => mode.name == saved, orElse: () => ThemeMode.system);
  }

  static Future<void> choose(ThemeMode chosen) {
    mode.value = chosen;
    return Cache.write('appearance', chosen.name);
  }
}
