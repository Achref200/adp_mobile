import 'dart:math';
import 'package:adp_mobile/app/router.dart' as app;
import 'package:adp_mobile/core/design/motion.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:adp_mobile/core/storage/cache.dart';
import 'package:adp_mobile/features/auth/cosmos.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

/// First opening. One scene, three moments: the diaspora across the world, the
/// island, the association. The finger drives it; nothing else asks for attention.
class WelcomePage extends StatefulWidget {
  const WelcomePage({super.key});
  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage> with SingleTickerProviderStateMixin {
  static const _moments = [
    ('Partout\ndans le monde.', 'La diaspora djerbienne vit sur plusieurs continents.'),
    ('Une seule île.', 'Environ 400 ordinateurs sont déjà dans les écoles de Djerba. L’objectif : 1 100.'),
    ('Rejoignez\nle projet.', 'Suivre, donner, adhérer. D’où que vous soyez.'),
  ];
  final _pages = PageController(), _scene = CosmosState();
  late final Ticker _clock = createTicker((elapsed) {
    _scene.time = elapsed.inMicroseconds / 1e6;
    _scene.changed();
  });
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _pages.addListener(_follow);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) {
      _clock.stop();
      _scene.time = 3; // a still picture, fully formed
    } else if (!_clock.isActive) {
      _clock.start();
    }
  }

  void _follow() {
    final at = _pages.page ?? 0;
    _scene.page = context.reduceMotion ? at.roundToDouble() : at;
    _scene.changed();
  }

  @override
  void dispose() {
    _clock.dispose();
    _pages.dispose();
    _scene.dispose();
    super.dispose();
  }

  void _touch(Offset? at) {
    _scene.touch = at;
    if (!_clock.isActive) _scene.changed();
  }

  Future<void> _leave(String path) async {
    app.welcomeSeen = true;
    await Cache.write('welcome_seen', true);
    if (!mounted) return;
    context.go('/home');
    if (path != '/home') context.push(path);
  }

  void _turn(int to) => context.reduceMotion ? _pages.jumpToPage(to) : _pages.animateToPage(to, duration: const Duration(milliseconds: 1400), curve: Curves.easeInOutCubic);

  @override
  Widget build(BuildContext context) {
    final white = TextButton.styleFrom(foregroundColor: Colors.white), isLast = _page == _moments.length - 1;
    return AnnotatedRegion(
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: Colors.transparent),
      child: PopScope(
        canPop: _page == 0,
        onPopInvokedWithResult: (popped, _) => popped ? null : _turn(_page - 1),
        child: Scaffold(
          backgroundColor: CosmosPainter.ground,
          body: Listener(
            onPointerDown: (event) => _touch(event.localPosition), onPointerMove: (event) => _touch(event.localPosition), onPointerHover: (event) => _touch(event.localPosition),
            onPointerUp: (_) => _touch(null), onPointerCancel: (_) => _touch(null),
            child: Stack(children: [
              Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: CosmosPainter(_scene, label: context.t.labelMedium!)))),
              Positioned.fill(
                child: SafeArea(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: Column(children: [
                        SizedBox(
                          height: 52,
                          child: Row(children: [
                            const SizedBox(width: Gap.xl),
                            Expanded(child: Text('ADP', semanticsLabel: 'Association Djerba Project', style: context.t.titleMedium!.copyWith(color: Colors.white, letterSpacing: 1.5))),
                            if (!isLast) TextButton(onPressed: () => _leave('/home'), style: white, child: const Text('Passer')),
                            const SizedBox(width: Gap.s),
                          ]),
                        ),
                        Expanded(
                          child: Swipeable(
                            child: PageView.builder(
                              controller: _pages, itemCount: _moments.length,
                              onPageChanged: (page) { Haptic.tap(); setState(() => _page = page); },
                              itemBuilder: (_, index) => _Moment(_moments[index].$1, _moments[index].$2, index: index, pages: _pages),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.l, Gap.xl, Gap.l),
                          child: AnimatedSwitcher(
                            duration: Duration(milliseconds: context.reduceMotion ? 0 : 320), switchInCurve: Curves.easeOutCubic,
                            layoutBuilder: (current, before) => Stack(alignment: Alignment.bottomCenter, children: [...before, if (current != null) current]),
                            child: isLast
                                ? Column(key: const ValueKey('join'), mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                    FilledButton(onPressed: () => _leave('/register'), style: FilledButton.styleFrom(backgroundColor: context.c.lime, foregroundColor: const Color(0xFF0A2A30), shape: const StadiumBorder(), minimumSize: const Size(64, 58)), child: const Text('Créer mon compte')),
                                    const SizedBox(height: Gap.s),
                                    Wrap(alignment: WrapAlignment.spaceEvenly, children: [
                                      TextButton(onPressed: () => _leave('/login'), style: white, child: const Text('J’ai un compte')),
                                      TextButton(onPressed: () => _leave('/home'), style: white, child: const Text('Visiter d’abord')),
                                    ]),
                                  ])
                                : Align(key: const ValueKey('next'), alignment: Alignment.centerRight, heightFactor: 1, child: _Next(_pages, onTap: () => _turn(_page + 1))),
                          ),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Words that arrive a little after the picture, and leave a little before.
class _Moment extends StatelessWidget {
  const _Moment(this.title, this.text, {required this.index, required this.pages});
  final String title, text;
  final int index;
  final PageController pages;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: pages,
        builder: (context, child) {
          final off = pages.hasClients && pages.position.haveDimensions ? index - pages.page! : 0.0;
          return Opacity(opacity: (1 - off.abs() * 1.8).clamp(0, 1), child: Transform.translate(offset: Offset(context.reduceMotion ? 0 : off * 90, 0), child: child));
        },
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
                child: Column(mainAxisAlignment: MainAxisAlignment.end, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3, child: Semantics(header: true, child: Text(title, style: context.t.displaySmall!.copyWith(color: Colors.white, fontSize: 44, height: 1.06, letterSpacing: -1.2, fontWeight: FontWeight.w500)))),
                  const SizedBox(height: Gap.m),
                  Text(text, style: context.t.bodyLarge!.copyWith(color: const Color(0xFFB9D3D1))),
                ]),
              ),
            ),
          ),
        ),
      );
}

/// Round button; the ring around it shows how far we are.
class _Next extends StatelessWidget {
  const _Next(this.pages, {required this.onTap});
  final PageController pages;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Pressable(
        label: 'Continuer', onTap: onTap,
        child: SizedBox.square(
          dimension: 76,
          child: AnimatedBuilder(
            animation: pages,
            builder: (_, child) => CustomPaint(painter: _Ring(((pages.hasClients && pages.position.haveDimensions ? pages.page! : 0) + 1) / 3, context.c.lime), child: child),
            child: Padding(padding: const EdgeInsets.all(8), child: DecoratedBox(decoration: BoxDecoration(color: context.c.lime, shape: BoxShape.circle), child: const Icon(Icons.arrow_forward_rounded, color: Color(0xFF0A2A30), size: 28))),
          ),
        ),
      );
}

class _Ring extends CustomPainter {
  const _Ring(this.part, this.color);
  final double part;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final box = (Offset.zero & size).deflate(2), brush = Paint()..style = PaintingStyle.stroke..strokeWidth = 2.5..strokeCap = StrokeCap.round;
    canvas.drawArc(box, 0, 2 * pi, false, brush..color = Colors.white.withValues(alpha: .18));
    canvas.drawArc(box, -pi / 2, 2 * pi * part, false, brush..color = color);
  }

  @override
  bool shouldRepaint(_Ring old) => old.part != part || old.color != color;
}
