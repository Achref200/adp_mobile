import 'dart:async';
import 'package:adp_mobile/core/storage/cache.dart';
import 'package:adp_mobile/data/adp_api.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

/// The kinds of notification a person can switch off, with the names the server uses.
const noticeKinds = {
  'membership': ('Mon adhésion', 'Paiement reçu, validation, renouvellement'),
  'donation': ('Mes dons', 'Confirmation de chaque don'),
  'news': ('Actualités et projets', 'Quand l’équipe publie quelque chose d’important'),
  'events': ('Événements', 'Nouveaux rendez-vous'),
  'network': ('Annuaire', 'Demandes de contact et réponses'),
  'referral': ('Invitations', 'Quand une personne invitée nous rejoint'),
};

/// Push notifications. Firebase values come from the build configuration;
/// without them [available] is false and the app does not mention push at all.
abstract final class Push {
  static const _project = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const _sender = String.fromEnvironment('FIREBASE_SENDER_ID');
  static String get _apiKey => defaultTargetPlatform == TargetPlatform.iOS ? const String.fromEnvironment('FIREBASE_IOS_API_KEY') : const String.fromEnvironment('FIREBASE_ANDROID_API_KEY');
  static String get _appId => defaultTargetPlatform == TargetPlatform.iOS ? const String.fromEnvironment('FIREBASE_IOS_APP_ID') : const String.fromEnvironment('FIREBASE_ANDROID_APP_ID');
  static bool _started = false;
  static bool get available => _started;

  static Future<void> start({required void Function(String link) onOpen, required void Function() onReceive}) async {
    if (kIsWeb || _project.isEmpty || _appId.isEmpty) return;
    try {
      await Firebase.initializeApp(options: FirebaseOptions(apiKey: _apiKey, appId: _appId, messagingSenderId: _sender, projectId: _project));
      _started = true;
      void open(RemoteMessage message) {
        final link = message.data['link'];
        if (link is String && link.startsWith('/')) onOpen(link);
      }

      FirebaseMessaging.onMessage.listen((_) => onReceive());
      FirebaseMessaging.onMessageOpenedApp.listen(open);
      final first = await FirebaseMessaging.instance.getInitialMessage();
      if (first != null) open(first);
    } catch (error) {
      debugPrint('Push is unavailable: $error');
    }
  }

  static Future<Map<String, bool>> preferences() async {
    final saved = await Cache.read('push_preferences') as Map<String, dynamic>? ?? {};
    return {for (final kind in noticeKinds.keys) kind: saved[kind] as bool? ?? true};
  }

  static Future<bool> allowed() async => _started && (await FirebaseMessaging.instance.getNotificationSettings()).authorizationStatus == AuthorizationStatus.authorized;

  static Future<String?> token() async {
    if (!await allowed()) return null;
    try {
      return await FirebaseMessaging.instance.getToken();
    } catch (_) {
      return null;
    }
  }

  /// Asks the phone for permission. Only ever called from a button the person pressed.
  static Future<bool> ask(AdpApi api) async {
    if (!_started) return false;
    await FirebaseMessaging.instance.requestPermission();
    await sync(api);
    return allowed();
  }

  /// Tells the server about this phone and its preferences.
  static Future<void> sync(AdpApi api) async {
    final current = await token();
    if (current == null) return;
    try {
      await api.registerDevice(current, defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android', await preferences());
    } catch (_) {
      // Sent again at the next start.
    }
  }
}
