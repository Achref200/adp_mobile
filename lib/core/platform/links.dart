import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens the HelloAsso page. On iPhone it must be Safari itself: Apple lets an
/// association collect donations only outside the app unless Apple has approved
/// it as a nonprofit (App Review Guidelines 3.2.1 and 3.2.2).
Future<bool> openPayment(String url) => _open(Uri.parse(url), !kIsWeb && Platform.isAndroid ? LaunchMode.inAppBrowserView : LaunchMode.externalApplication, sameTab: true);
Future<bool> openOutside(Uri uri) => _open(uri, LaunchMode.externalApplication);

Future<bool> _open(Uri uri, LaunchMode mode, {bool sameTab = false}) async {
  try {
    return await launchUrl(uri, mode: mode, webOnlyWindowName: sameTab ? '_self' : null);
  } catch (_) {
    return false;
  }
}
