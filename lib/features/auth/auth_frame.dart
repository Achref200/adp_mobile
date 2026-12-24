import 'package:adp_mobile/core/design/components.dart';
import 'package:adp_mobile/core/design/cover.dart';
import 'package:adp_mobile/core/design/glass.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Same place for signing in, creating an account and changing a password: the
/// ADP colour and logo above, the form on a sheet below.
class AuthFrame extends StatelessWidget {
  const AuthFrame({super.key, required this.title, required this.text, required this.children, this.turn = 0, this.leading = const CloseTo(), this.above});
  final String title, text;
  final List<Widget> children;

  /// Turns the logo in the header, in half-turns. It moves when the step changes.
  final double turn;
  final Widget leading;
  final Widget? above;

  @override
  Widget build(BuildContext context) => Scaffold(
        extendBodyBehindAppBar: true,
        appBar: AdpBar(onDeep: true, leading: leading),
        body: LayoutBuilder(builder: (context, box) {
          final side = ((box.maxWidth - 520) / 2).clamp(Gap.page, double.infinity);
          return ListView(
            padding: EdgeInsets.zero, keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              ColoredBox(
                color: context.c.deep,
                child: TweenAnimationBuilder(
                  tween: Tween(begin: turn, end: turn), duration: Duration(milliseconds: context.reduceMotion ? 0 : 620), curve: Curves.easeOutCubic,
                  builder: (_, value, child) => CustomPaint(painter: AdpMark(from: context.c.lime.withValues(alpha: .5), to: const Color(0xFF1C7C82), center: const Alignment(1.02, -.5), size: 1.05, turn: value * 3.1416), child: child),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(side, MediaQuery.paddingOf(context).top + Gap.xl, side, Gap.xl),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 270),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Semantics(header: true, child: Text(title, style: context.t.displaySmall!.copyWith(color: Colors.white))),
                          const SizedBox(height: Gap.s),
                          Text(text, style: context.t.bodyMedium!.copyWith(color: const Color(0xFFD6E8E6))),
                          if (above != null) ...[const SizedBox(height: Gap.l), above!],
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
              ColoredBox(
                color: context.c.deep,
                child: DecoratedBox(
                  decoration: BoxDecoration(color: context.c.canvas, borderRadius: const BorderRadius.only(topRight: Radius.circular(Corner.large), topLeft: Radius.circular(Corner.small))),
                  child: Padding(padding: EdgeInsets.fromLTRB(side, Gap.xl, side, Gap.xxl + MediaQuery.paddingOf(context).bottom), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children)),
                ),
              ),
            ],
          );
        }),
      );
}

/// Switches between signing in and creating an account, keeping where to go next.
class AuthSwitch extends StatelessWidget {
  const AuthSwitch({super.key, required this.creating, this.from});
  final bool creating;
  final String? from;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: Gap.xl),
        child: Segments(
          options: const {false: 'J’ai un compte', true: 'Je m’inscris'}, value: creating,
          onChanged: (creating) => context.pushReplacement(Uri(path: creating ? '/register' : '/login', queryParameters: {if (from != null) 'from': from}).toString()),
        ),
      );
}
