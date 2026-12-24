import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:adp_mobile/core/design/cover.dart';
import 'package:flutter/material.dart';

/// What moves in the scene. The page changes it, the painter reads it.
class CosmosState extends ChangeNotifier {
  /// 0 the world, 1 Djerba, 2 the ADP logo, and everything in between.
  double page = 0;

  /// Seconds since the opening.
  double time = 0;

  /// Where the finger is: the lights move away from it.
  Offset? touch;
  void changed() => notifyListeners();
}

/// The same lights draw the Earth, then the island of Djerba, then the ADP logo.
class CosmosPainter extends CustomPainter {
  CosmosPainter(this.state, {required this.label}) : super(repaint: state);
  final CosmosState state;
  final TextStyle label;

  static const ground = Color(0xFF03161A);
  static const _colors = [Color(0xFF56C7BF), Color(0xFFC6E85A), Color(0xFFF2FFFB)];
  static const _count = 3200;
  static final _lights = _Lights(_count);
  static const _isle = .74;
  static const _djerba = (lat: 33.8, lon: 10.9);

  /// Cities where people from Djerba may live: an illustration, not statistics.
  static const _cities = [(48.9, 2.3), (45.5, -73.6), (52.5, 13.4), (25.2, 55.3), (6.5, 3.4), (40.7, -74.0), (45.5, 9.2), (-23.5, -46.6), (1.35, 103.8)];
  static const _towns = [('Houmt Souk', 10.857, 33.876), ('Midoun', 10.992, 33.808), ('Guellala', 10.86, 33.728), ('Ajim', 10.757, 33.722)];

  static final _buckets = List.generate(9, (_) => Float32List(_count * 2));
  static final _filled = Int32List(9);

  static double _ease(double t) => t * t * (3 - 2 * t);

  @override
  void paint(Canvas canvas, Size size) {
    final time = state.time, page = state.page.clamp(0.0, 2.0), unit = min(size.width * .53, size.height * .29);
    final middle = Offset(size.width / 2, size.height * .36);
    canvas.drawRect(Offset.zero & size, Paint()..color = ground);
    _glow(canvas, size, middle, unit, page);

    _air(canvas, middle, unit, page);

    final from = page.floor().clamp(0, 1), step = page - from, arrival = (time / 2.2).clamp(0.0, 1.0);
    // The world: turned towards the Mediterranean, swaying; then a dive to the island.
    final west = -.12 + sin(time * .2) * .3 * (1 - page.clamp(0, 1)) - (1 - _ease(arrival)) * 1.9;
    final view = _World(turn: _djerba.lon * pi / 180 + west, tilt: .5, zoom: 1 + page.clamp(0, 1) * 1.1);
    final islandTurn = sin(time * .35) * .14, islandTilt = .78 + sin(time * .27) * .05;
    final logoTurn = sin(time * .55) * .42;

    _filled.fillRange(0, 9, 0);
    final l = _lights, out = Float64List(3), next = Float64List(3);
    void place(int shape, int i, Float64List to) {
      final x = l.at[shape][i * 3], y = l.at[shape][i * 3 + 1], z = l.at[shape][i * 3 + 2];
      switch (shape) {
        case 0:
          view.put(x, y, z, to);
        case 1:
          final a = x * cos(islandTurn) - y * sin(islandTurn), b = x * sin(islandTurn) + y * cos(islandTurn);
          to[0] = a * _isle;
          to[1] = (b * cos(islandTilt) - z * sin(islandTilt)) * _isle;
          to[2] = (b * sin(islandTilt) + z * cos(islandTilt)) * _isle;
        default:
          to[0] = x * cos(logoTurn) + z * sin(logoTurn);
          to[1] = y;
          to[2] = -x * sin(logoTurn) + z * cos(logoTurn);
      }
    }

    final touch = state.touch;
    for (var i = 0; i < _count; i++) {
      final late = l.late[i];
      place(from, i, out);
      var kind = l.kind[from][i];
      if (step > 0) {
        final t = _ease((step * 1.6 - late * .6).clamp(0.0, 1.0));
        place(from + 1, i, next);
        // On the way the lights leave their surface and swirl.
        final away = sin(pi * t) * .55, a = l.angle[i] + t * 2.4;
        for (var k = 0; k < 3; k++) {
          out[k] += (next[k] - out[k]) * t;
        }
        out[0] += cos(a) * away * late;
        out[1] += sin(a) * away * late;
        out[2] += away * (late - .3);
        if (t > .5) kind = l.kind[from + 1][i];
      }
      if (arrival < 1) {
        final t = 1 - _ease((arrival * 1.5 - late * .5).clamp(0.0, 1.0));
        out[0] += cos(l.angle[i]) * 2.6 * t;
        out[1] += sin(l.angle[i]) * 2.6 * t;
        out[2] += (late - .5) * 2 * t;
      }
      final near = 3.4 / (3.4 - out[2].clamp(-3.0, 2.4));
      var x = middle.dx + out[0] * unit * near, y = middle.dy + out[1] * unit * near;
      if (touch != null) {
        final dx = x - touch.dx, dy = y - touch.dy, d = sqrt(dx * dx + dy * dy);
        if (d < 96 && d > .1) {
          final push = pow(1 - d / 96, 2) * 54;
          x += dx / d * push;
          y += dy / d * push;
        }
      }
      if (x < -8 || y < -8 || x > size.width + 8 || y > size.height + 8) continue;
      // Only the Earth has a far side to dim; the other two are seen whole.
      final front = out[2] + page.clamp(0, 1) * (.75 + late * .5), depth = front < -.05 ? 0 : (front < .62 ? 1 : 2);
      final bucket = kind * 3 + depth, n = _filled[bucket];
      _buckets[bucket][n] = x;
      _buckets[bucket][n + 1] = y;
      _filled[bucket] = n + 2;
    }

    final dot = (size.shortestSide / 390).clamp(.9, 1.6), brush = Paint()..strokeCap = StrokeCap.round;
    for (var bucket = 0; bucket < 9; bucket++) {
      if (_filled[bucket] == 0) continue;
      final depth = bucket % 3, color = _colors[bucket ~/ 3], points = Float32List.sublistView(_buckets[bucket], 0, _filled[bucket]);
      if (depth == 2) canvas.drawRawPoints(ui.PointMode.points, points, brush..strokeWidth = 7 * dot..color = color.withValues(alpha: .07));
      canvas.drawRawPoints(ui.PointMode.points, points, brush..strokeWidth = const [1.0, 1.8, 2.3][depth] * dot..color = color.withValues(alpha: const [.16, .85, 1.0][depth]));
    }

    _routes(canvas, view, middle, unit, ((1 - page * 2.4) * (arrival - .6) * 2.5).clamp(0.0, 1.0), time);
    _places(canvas, middle, unit, islandTurn, islandTilt, (1 - (page - 1).abs() * 3.5).clamp(0.0, 1.0));
  }

  /// Faint light behind the subject, and still stars that slide with the pages.
  void _glow(Canvas canvas, Size size, Offset middle, double unit, double page) {
    final color = Color.lerp(const Color(0xFF0E5E63), const Color(0xFF2E6B3A), (page - 1).clamp(0, 1))!;
    canvas.drawCircle(middle, unit * 1.7, Paint()..shader = ui.Gradient.radial(middle, unit * 1.7, [color.withValues(alpha: .5), color.withValues(alpha: 0)]));
    final stars = Float32List(140), random = Random(3);
    for (var i = 0; i < 140; i += 2) {
      stars[i] = (random.nextDouble() * 1.4 - page * .08 * (1 + i % 3)) * size.width;
      stars[i + 1] = random.nextDouble() * size.height;
    }
    canvas.drawRawPoints(ui.PointMode.points, stars, Paint()..strokeWidth = 1.2..strokeCap = StrokeCap.round..color = Colors.white.withValues(alpha: .28));
  }

  /// The thin air around the Earth, lit from the upper left.
  void _air(Canvas canvas, Offset middle, double unit, double page) {
    final shown = (1 - page * 2.2).clamp(0.0, 1.0) * (state.time / 2.2).clamp(0.0, 1.0);
    if (shown == 0) return;
    final radius = unit * (1 + page * 1.1) * 1.046, box = Rect.fromCircle(center: middle, radius: radius);
    canvas.drawCircle(middle, radius, Paint()..shader = ui.Gradient.radial(middle, radius, [_colors[0].withValues(alpha: 0), _colors[0].withValues(alpha: .16 * shown)], [.72, 1]));
    canvas.drawCircle(middle, radius, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.2..shader = ui.Gradient.linear(box.topLeft, box.bottomRight, [_colors[2].withValues(alpha: .75 * shown), _colors[0].withValues(alpha: .05 * shown)]));
  }

  /// Light travelling along great circles, from the cities to the island.
  void _routes(Canvas canvas, _World view, Offset middle, double unit, double shown, double time) {
    if (shown <= 0) return;
    final home = _World.point(_djerba.lat, _djerba.lon), to = Float64List(3);
    Offset? project(double x, double y, double z) {
      view.put(x, y, z, to);
      if (to[2] < .02) return null;
      final near = 3.4 / (3.4 - to[2]);
      return middle + Offset(to[0], to[1]) * unit * near;
    }

    final line = Paint()..strokeWidth = 1.1..strokeCap = StrokeCap.round;
    for (final (index, (lat, lon)) in _cities.indexed) {
      final city = _World.point(lat, lon);
      final wide = acos((city.$1 * home.$1 + city.$2 * home.$2 + city.$3 * home.$3).clamp(-1.0, 1.0)), pulse = (time * .22 + index * .23) % 1.35;
      Offset? before;
      for (var k = 0; k <= 36; k++) {
        final s = k / 36, a = sin((1 - s) * wide) / sin(wide), b = sin(s * wide) / sin(wide), up = 1 + sin(pi * s) * wide * .2;
        final at = project((city.$1 * a + home.$1 * b) * up, (city.$2 * a + home.$2 * b) * up, (city.$3 * a + home.$3 * b) * up);
        if (at != null && before != null) {
          final behind = pulse - s, lit = behind >= 0 && behind < .3 ? 1 - behind / .3 : 0.0;
          canvas.drawLine(before, at, line..color = Color.lerp(_colors[0].withValues(alpha: .28 * shown), _colors[1].withValues(alpha: shown), lit)!..strokeWidth = 1.1 + lit * 1.3);
        }
        before = at;
      }
    }
    final beacon = project(home.$1, home.$2, home.$3);
    if (beacon == null) return;
    for (final phase in [0.0, .5]) {
      final wave = (time * .5 + phase) % 1;
      canvas.drawCircle(beacon, 4 + wave * 26, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.4..color = _colors[1].withValues(alpha: (1 - wave) * .8 * shown));
    }
    canvas.drawCircle(beacon, 4, Paint()..color = _colors[1].withValues(alpha: shown));
  }

  /// Four towns stand up on the island.
  void _places(Canvas canvas, Offset middle, double unit, double turn, double tilt, double shown) {
    if (shown <= 0) return;
    for (final (name, lon, lat) in _towns) {
      final (x, y) = _Lights.onIsland(lon, lat);
      final a = x * cos(turn) - y * sin(turn), b = x * sin(turn) + y * cos(turn);
      final near = 3.4 / (3.4 - b * sin(tilt) * _isle), foot = middle + Offset(a, b * cos(tilt)) * _isle * unit * near, head = foot - Offset(0, 34 * shown);
      canvas.drawLine(foot, head, Paint()..strokeWidth = 1.2..color = Colors.white.withValues(alpha: .7 * shown));
      canvas.drawCircle(foot, 3.4, Paint()..color = _colors[1].withValues(alpha: shown));
      final text = TextPainter(text: TextSpan(text: name, style: label.copyWith(color: Colors.white.withValues(alpha: shown), shadows: [for (final blur in [3.0, 6.0, 10.0]) Shadow(color: ground.withValues(alpha: shown), blurRadius: blur)])), textDirection: TextDirection.ltr)..layout();
      text.paint(canvas, head - Offset(text.width / 2, text.height + 3));
      text.dispose();
    }
  }

  @override
  bool shouldRepaint(CosmosPainter old) => old.state != state || old.label != label;
}

/// The Earth as seen from outside.
class _World {
  _World({required this.turn, required double tilt, required this.zoom}) : _ct = cos(turn), _st = sin(turn), _ci = cos(tilt), _si = sin(tilt);
  final double turn, zoom;
  final double _ct, _st, _ci, _si;

  static (double, double, double) point(double lat, double lon) {
    final a = lat * pi / 180, b = lon * pi / 180;
    return (cos(a) * sin(b), -sin(a), cos(a) * cos(b));
  }

  void put(double x, double y, double z, Float64List to) {
    final a = x * _ct - z * _st, b = x * _st + z * _ct;
    to[0] = a * zoom;
    to[1] = (y * _ci + b * _si) * zoom;
    to[2] = (b * _ci - y * _si) * zoom;
  }
}

/// Where each light stands in the three shapes. Worked out once.
class _Lights {
  _Lights(int count) : at = [for (var i = 0; i < 3; i++) Float32List(count * 3)], kind = [for (var i = 0; i < 3; i++) Uint8List(count)], late = Float32List(count), angle = Float32List(count) {
    final random = Random(11);
    double any() => random.nextDouble();
    void put(int shape, int i, double x, double y, double z, int color) {
      at[shape][i * 3] = x;
      at[shape][i * 3 + 1] = y;
      at[shape][i * 3 + 2] = z;
      kind[shape][i] = color;
    }

    final island = Path()..addPolygon([for (final (lon, lat) in _coast) Offset(onIsland(lon, lat).$1, onIsland(lon, lat).$2)], true);
    final edges = island.computeMetrics().first;
    final strand = AdpMark.strand;
    // Evenly spread, like seeds in a sunflower: outlines read better than with chance alone.
    final land = [
      for (var k = 0; k < _seeds; k++)
        if (_isLand(asin(1 - 2 * (k + .5) / _seeds) * 180 / pi + (any() - .5) * 2.5, (k * 137.50776) % 360 - 180)) (asin(1 - 2 * (k + .5) / _seeds) * 180 / pi, (k * 137.50776) % 360 - 180),
    ]..shuffle(random);
    // Each shape keeps its own count, or one would leave holes in the other.
    final seeds = [0, 0];
    Offset inside(int which, Path shape, Rect box) {
      while (true) {
        final seed = ++seeds[which];
        final spot = Offset(box.left + (seed * .7548776662) % 1 * box.width, box.top + (seed * .5698402910) % 1 * box.height);
        if (shape.contains(spot)) return spot;
      }
    }

    final shore = count * 2 ~/ 5;
    for (var i = 0; i < count; i++) {
      late[i] = any();
      angle[i] = any() * 2 * pi;
      // The Earth: land only.
      final (lat, lon) = land[i % land.length];
      final (x, y, z) = _World.point(lat, lon);
      put(0, i, x, y, z, any() < .05 ? 2 : 0);
      // The island: its real coast, with some thickness, and its ground.
      if (i < shore) {
        final spot = edges.getTangentForOffset(edges.length * i / shore)!.position;
        put(1, i, spot.dx, spot.dy, i % 3 == 0 ? 0 : -any() * .1, 1);
      } else {
        final spot = inside(0, island, island.getBounds());
        put(1, i, spot.dx, spot.dy, 0, any() < .06 ? 2 : 0);
      }
      // The logo: two strands, the second one turned half-way round.
      final spot = inside(1, strand, strand.getBounds()), flip = i.isEven ? 1 : -1;
      put(2, i, (spot.dx - 499) / 470 * flip, (spot.dy - 518) / 470 * flip, (i % 3 - 1) * .05, i.isEven ? 0 : 1);
    }
  }
  static const _seeds = 9500;
  final List<Float32List> at;
  final List<Uint8List> kind;
  final Float32List late, angle;

  static (double, double) onIsland(double lon, double lat) => ((lon - 10.895) * .831 / .142, (33.774 - lat) / .142);

  static bool _isLand(double lat, double lon) => (_land[(lat / 5).round() * 5] ?? const []).any((span) => lon >= span.$1 && lon <= span.$2);

  /// Coast of Djerba, longitude and latitude. © OpenStreetMap contributors, ODbL.
  static const _coast = [
    (10.727, 33.763), (10.741, 33.716), (10.749, 33.717), (10.761, 33.699), (10.780, 33.704), (10.790, 33.697), (10.791, 33.722), (10.814, 33.736), (10.832, 33.735), (10.877, 33.690), (10.880, 33.679), (10.869, 33.654), (10.874, 33.639),
    (10.887, 33.632), (10.890, 33.663), (10.897, 33.673), (10.915, 33.680), (10.918, 33.670), (10.925, 33.656), (10.927, 33.656), (10.916, 33.678), (10.940, 33.694), (10.953, 33.723), (10.967, 33.728), (10.970, 33.711), (10.965, 33.694),
    (10.968, 33.689), (10.970, 33.692), (10.973, 33.694), (10.967, 33.681), (10.972, 33.682), (10.988, 33.699), (10.988, 33.727), (10.996, 33.751), (11.021, 33.758), (11.046, 33.779), (11.058, 33.778), (11.060, 33.790), (11.057, 33.789),
    (11.052, 33.792), (11.050, 33.804), (11.056, 33.790), (11.061, 33.799), (11.056, 33.825), (11.013, 33.834), (10.934, 33.895), (10.892, 33.916), (10.927, 33.898), (10.934, 33.878), (10.911, 33.873), (10.876, 33.878), (10.858, 33.890),
    (10.853, 33.887), (10.793, 33.903), (10.793, 33.898), (10.744, 33.889), (10.742, 33.879), (10.748, 33.881), (10.745, 33.870), (10.751, 33.862), (10.743, 33.856), (10.749, 33.840), (10.749, 33.799),
  ];

  /// Land by latitude, in spans of longitude. Rough on purpose: it is only ever seen as scattered lights.
  static const _land = <int, List<(double, double)>>{
    80: [(-60, -20), (15, 25)], 75: [(-120, -80), (-58, -20), (55, 68), (90, 112)], 70: [(-160, -72), (-53, -23), (18, 30), (68, 178)], 65: [(-165, -88), (-78, -64), (-52, -40), (-23, -14), (12, 178)],
    60: [(-162, -95), (-77, -65), (-46, -43), (6, 18), (22, 165)], 55: [(-131, -82), (-79, -60), (-8, -6), (-4, -1), (9, 14), (21, 140), (156, 162)], 50: [(-126, -57), (-5, 1), (2, 141)], 45: [(-123, -62), (-1, 12), (14, 30), (37, 48), (53, 141)],
    40: [(-124, -74), (-8, 0), (8.5, 9.5), (15, 17), (20, 24), (27, 49), (53, 125), (140, 141)], 35: [(-120, -77), (-5, 10.5), (24, 26), (33, 34), (36, 120), (127, 129), (133, 140)], 30: [(-115, -90), (-84, -82), (-9, 48), (51, 121)],
    25: [(-112, -98), (-81, -80), (-14, 35), (37, 50), (62, 119), (121, 122)], 20: [(-105, -97), (-90, -88), (-77, -75), (-72, -69), (-16, 37), (40, 57), (73, 86), (93, 110)], 15: [(-97, -84), (-17, 39), (43, 52), (74, 80), (95, 109), (120, 122)],
    10: [(-85, -83), (-75, -62), (-14, 50), (76, 80), (98, 99.5), (105, 107), (123, 125)], 5: [(-77, -52), (-8, -4), (8, 48), (80, 81.5), (101, 103), (115, 118)], 0: [(-80, -50), (9, 43), (99, 103), (109, 117), (120, 122)], -5: [(-81, -35), (12, 39), (103, 105), (120, 122), (135, 150)],
    -10: [(-78, -36), (14, 40), (143, 150)], -15: [(-76, -39), (12, 40), (47, 50), (126, 136), (142, 145)], -20: [(-70, -40), (13, 35), (44, 48), (119, 148)], -25: [(-70, -47), (15, 33), (44, 47), (114, 152)], -30: [(-71, -50), (17, 31), (115, 153)],
    -35: [(-72, -57), (19, 24), (117, 119), (136, 150), (173, 174)], -40: [(-73, -62), (145, 148), (173, 177)], -45: [(-74, -66), (167, 171)], -50: [(-75, -68)], -55: [(-70, -66)],
  };
}
