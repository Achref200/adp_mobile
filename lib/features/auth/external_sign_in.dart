import 'dart:async';
import 'package:adp_mobile/core/design/components.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:adp_mobile/core/network/api_client.dart';
import 'package:adp_mobile/core/platform/google_auth.dart';
import 'package:adp_mobile/core/storage/cache.dart';
import 'package:adp_mobile/state/app_cubits.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/semantics.dart';
import 'package:go_router/go_router.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

/// Google and Apple, only where they really work. Signing in and creating an
/// account are the same tap: the server recognises the person or creates them.
class ExternalSignIn extends StatefulWidget {
  const ExternalSignIn({super.key, this.from, this.inviteCode});
  final String? from;
  final String? Function()? inviteCode;
  @override
  State<ExternalSignIn> createState() => _ExternalSignInState();
}

class _ExternalSignInState extends State<ExternalSignIn> {
  StreamSubscription<String>? _web;
  String? _prepared;

  void _prepare(String? clientId) {
    if (_prepared == clientId || !GoogleAuth.canUse(clientId)) return;
    _prepared = clientId;
    if (kIsWeb) _web ??= GoogleAuth.webTokens.listen((token) => _finish('google', {'idToken': token}));
    // Started ahead of the tap so that the Google window opens at once.
    GoogleAuth.start(clientId!).then((_) => mounted && kIsWeb ? setState(() {}) : null, onError: (_) {});
  }

  @override
  void dispose() {
    _web?.cancel();
    super.dispose();
  }

  Future<void> _finish(String provider, Map<String, dynamic> body) async {
    final code = widget.inviteCode?.call() ?? await Cache.read('invite_code');
    if (!mounted) return;
    // Everything is read before the await: the router replaces this page as soon as the person is known.
    final session = context.read<SessionCubit>(), router = GoRouter.of(context);
    try {
      final isNew = await session.external(provider, {...body, if (code is String && code.isNotEmpty) 'referralCode': code});
      final user = session.state.user;
      if (isNew || (user?.incomplete ?? false)) router.push(Uri(path: '/me', queryParameters: {'welcome': '1'}).toString());
    } on ApiException catch (error) {
      if (mounted) say(context, error.message, isError: true);
    }
  }

  Future<void> _google(String clientId) async {
    String? token;
    try {
      token = await GoogleAuth.signIn(clientId);
    } catch (error) {
      debugPrint('Google: $error');
      throw const ApiException('Google n’a pas répondu. Réessayez, ou utilisez votre e-mail.');
    }
    if (token != null) await _finish('google', {'idToken': token});
  }

  Future<void> _apple() async {
    try {
      final credential = await SignInWithApple.getAppleIDCredential(scopes: [AppleIDAuthorizationScopes.email, AppleIDAuthorizationScopes.fullName]);
      if (credential.identityToken == null) return;
      await _finish('apple', {
        'idToken': credential.identityToken, 'authorizationCode': credential.authorizationCode,
        // Apple gives the name once, at the very first sign-in.
        if (credential.givenName?.isNotEmpty ?? false) 'firstName': credential.givenName, if (credential.familyName?.isNotEmpty ?? false) 'lastName': credential.familyName,
      });
    } on SignInWithAppleAuthorizationException catch (error) {
      if (error.code == AuthorizationErrorCode.canceled) return;
      throw const ApiException('Apple n’a pas répondu. Réessayez, ou utilisez votre e-mail.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final config = context.watch<ConfigCubit>().state;
    _prepare(config.googleClientId);
    final apple = config.apple && !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
    // Apple requires an equivalent choice next to Google on iPhone (guideline 4.8).
    final google = GoogleAuth.canUse(config.googleClientId) && (apple || kIsWeb || defaultTargetPlatform != TargetPlatform.iOS);
    if (!google && !apple) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (apple) ...[SignInWithAppleButton(onPressed: () => _guard(_apple), text: 'Continuer avec Apple', height: 54, borderRadius: Corner.control, style: Theme.of(context).brightness == Brightness.dark ? SignInWithAppleButtonStyle.white : SignInWithAppleButtonStyle.black), const SizedBox(height: Gap.m)],
      if (google) kIsWeb ? Center(child: SizedBox(height: 44, child: GoogleAuth.webButton())) : GoogleButton(onPressed: () => _google(config.googleClientId!)),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: Gap.xl),
        child: Row(children: [const Expanded(child: Divider()), Padding(padding: const EdgeInsets.symmetric(horizontal: Gap.m), child: Text('ou avec un e-mail', style: context.t.bodySmall)), const Expanded(child: Divider())]),
      ),
    ]);
  }

  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } on ApiException catch (error) {
      if (mounted) say(context, error.message, isError: true);
    }
  }
}

/// Follows Google's branding: white ground, their coloured G, neutral text.
class GoogleButton extends StatefulWidget {
  const GoogleButton({super.key, required this.onPressed});
  final Future<void> Function() onPressed;
  @override
  State<GoogleButton> createState() => _GoogleButtonState();
}

class _GoogleButtonState extends State<GoogleButton> {
  bool _busy = false;
  Future<void> _run() async {
    if (_busy) return;
    setState(() => _busy = true);
    SemanticsService.sendAnnouncement(View.of(context), 'Ouverture de Google', TextDirection.ltr);
    try {
      await widget.onPressed();
    } on ApiException catch (error) {
      if (mounted) say(context, error.message, isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => OutlinedButton(
        onPressed: _run, style: OutlinedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xFF1F1F1F), side: const BorderSide(color: Color(0xFF747775))),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          SizedBox.square(dimension: 20, child: _busy ? const CircularProgressIndicator(strokeWidth: 2.5, color: Color(0xFF4285F4)) : const CustomPaint(painter: _GoogleG())),
          const SizedBox(width: Gap.m),
          Flexible(child: Text(_busy ? 'Connexion en cours…' : 'Continuer avec Google')),
        ]),
      );
}

class _GoogleG extends CustomPainter {
  const _GoogleG();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    void shape(Color color, Path path) => canvas.drawPath(path, Paint()..color = color);
    shape(const Color(0xFF4285F4), Path()..moveTo(23.49, 12.27)..cubicTo(23.49, 11.48, 23.42, 10.73, 23.3, 10)..lineTo(12, 10)..lineTo(12, 14.51)..lineTo(18.47, 14.51)..cubicTo(18.18, 15.99, 17.33, 17.24, 16.07, 18.09)..lineTo(16.07, 21.09)..lineTo(19.93, 21.09)..cubicTo(22.19, 19, 23.49, 15.92, 23.49, 12.27)..close());
    shape(const Color(0xFF34A853), Path()..moveTo(12, 24)..cubicTo(15.24, 24, 17.95, 22.92, 19.93, 21.09)..lineTo(16.07, 18.09)..cubicTo(14.99, 18.81, 13.62, 19.25, 12, 19.25)..cubicTo(8.87, 19.25, 6.22, 17.14, 5.27, 14.29)..lineTo(1.29, 14.29)..lineTo(1.29, 17.38)..cubicTo(3.26, 21.3, 7.31, 24, 12, 24)..close());
    shape(const Color(0xFFFBBC05), Path()..moveTo(5.27, 14.29)..cubicTo(5.02, 13.57, 4.89, 12.8, 4.89, 12)..cubicTo(4.89, 11.2, 5.03, 10.43, 5.27, 9.71)..lineTo(5.27, 6.62)..lineTo(1.29, 6.62)..cubicTo(.47, 8.24, 0, 10.06, 0, 12)..cubicTo(0, 13.94, .47, 15.76, 1.29, 17.38)..close());
    shape(const Color(0xFFEA4335), Path()..moveTo(12, 4.75)..cubicTo(13.77, 4.75, 15.35, 5.36, 16.6, 6.55)..lineTo(20.02, 3.13)..cubicTo(17.95, 1.19, 15.24, 0, 12, 0)..cubicTo(7.31, 0, 3.26, 2.7, 1.29, 6.62)..lineTo(5.27, 9.71)..cubicTo(6.22, 6.86, 8.87, 4.75, 12, 4.75)..close());
  }

  @override
  bool shouldRepaint(_GoogleG old) => false;
}
