import 'dart:async';
import 'package:adp_mobile/core/platform/google_button_stub.dart' if (dart.library.js_interop) 'package:adp_mobile/core/platform/google_button_web.dart' as web_button;
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// Google sign-in. The web client ID comes from the server; the iPhone also
/// needs its own, given at build time.
abstract final class GoogleAuth {
  static const _iosClientId = String.fromEnvironment('GOOGLE_IOS_CLIENT_ID');
  static final _tokens = StreamController<String>.broadcast();
  static Future<void>? _starting;

  static bool canUse(String? webClientId) => webClientId != null && (kIsWeb || defaultTargetPlatform == TargetPlatform.android || (defaultTargetPlatform == TargetPlatform.iOS && _iosClientId.isNotEmpty));

  /// Google allows one initialisation per run of the app.
  static Future<void> start(String webClientId) => _starting ??= () async {
        await GoogleSignIn.instance.initialize(
          clientId: kIsWeb ? webClientId : (defaultTargetPlatform == TargetPlatform.iOS ? _iosClientId : null),
          serverClientId: kIsWeb ? null : webClientId,
        );
        if (kIsWeb) {
          GoogleSignIn.instance.authenticationEvents.listen((event) {
            if (event is GoogleSignInAuthenticationEventSignIn && event.user.authentication.idToken != null) _tokens.add(event.user.authentication.idToken!);
          }, onError: (Object error) => debugPrint('Google: $error'));
        }
      }().catchError((Object error) {
        _starting = null;
        throw error;
      });

  /// On the web Google draws its own button and answers here.
  static Stream<String> get webTokens => _tokens.stream;
  static Widget webButton() => web_button.googleButton();

  /// Returns null when the person closes the Google window: that is not an error.
  static Future<String?> signIn(String webClientId) async {
    await start(webClientId);
    try {
      final account = await GoogleSignIn.instance.authenticate();
      return account.authentication.idToken;
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled || error.code == GoogleSignInExceptionCode.interrupted) return null;
      rethrow;
    }
  }

  static Future<void> forget() async {
    if (_starting != null) await GoogleSignIn.instance.signOut().catchError((_) {});
  }
}
