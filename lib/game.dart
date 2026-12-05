import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'store.dart';

enum Kind { low, high, wall, coin, pickup }

class Item {
  final Kind kind;
  final int lane;
  final double len;
  final String tool;
  double x, y, z;
  Item(this.kind, this.lane, this.z, {this.len = 0.5, this.y = 0, this.tool = ''})
      : x = lane.toDouble();
}

class Game extends ChangeNotifier {
  final _rng = Random();
  final List<Item> items = [];
  final Map<String, double> active = {};
  int lane = 0, prevLane = 0, coins = 0;
  double x = 0, y = 0, vy = 0, slide = 0, time = 0, distance = 0, score = 0;
  double speed = 9, invulnerable = 0, stumble = 0, chaserZ = -0.9, _toNext = 18;
  bool over = false, paused = false;

  bool on(String id) => (active[id] ?? 0) > 0;
  int get multiplier => on('double') ? 2 : 1;

  void move(int d) {
    if (over || paused) return;
    final next = (lane + d).clamp(-1, 1);
    if (next == lane) return;
    prevLane = lane;
    lane = next;
  }

  void jump() {
    if (over || paused || on('rocket') || y > 0.01) return;
    vy = 7.9;
    slide = 0;
  }

  void duck() {
    if (over || paused || on('rocket')) return;
    if (y > 0) vy = -12;
    slide = 0.75;
  }

  void use(String id) => active[id] = tools.firstWhere((t) => t.id == id).seconds;

  void revive() {
    over = false;
    paused = false;
    stumble = 0;
    chaserZ = -2.5;
    invulnerable = 2;
    y = 0;
    vy = 0;
    items.removeWhere((i) => i.z < 20);
    notifyListeners();
  }

  void update(double dt) {
    if (paused) return;
    time += dt;
    if (over) {
      chaserZ += (-0.45 - chaserZ) * min(1.0, dt * 5);
      notifyListeners();
      return;
    }
    final flying = on('rocket');
    speed = min(20.0, 9 + distance / 120);
    final v = flying ? speed * 1.8 : speed;
    distance += v * dt;
    score += v * dt * multiplier;

    for (final k in active.keys.toList()) {
      active[k] = active[k]! - dt;
      if (active[k]! <= 0) {
        active.remove(k);
        if (k == 'rocket') invulnerable = 1.5;
      }
    }
    invulnerable = max(0.0, invulnerable - dt);
    stumble = max(0.0, stumble - dt);
    slide = max(0.0, slide - dt);

    x += (lane - x).clamp(-9 * dt, 9 * dt);
    if (on('rocket')) {
      y += (2.8 - y) * min(1.0, dt * 6);
      vy = 0;
    } else {
      vy -= 22 * dt;
      y += vy * dt;
      if (y <= 0) {
        y = 0;
        vy = 0;
      }
    }
    final target = (stumble > 0 || time < 2.5) ? -0.9 : -3.2;
    chaserZ += (target - chaserZ) * min(1.0, dt * 3);

    _toNext -= v * dt;
    if (_toNext <= 0) _spawn();

    for (final i in items.toList()) {
      i.z -= v * dt;
      if (i.z + i.len < -3) {
        items.remove(i);
      } else if (i.kind == Kind.coin || i.kind == Kind.pickup) {
        _collect(i, dt);
      } else if (!over) {
        _collide(i);
      }
    }
    notifyListeners();
  }

  void _collect(Item i, double dt) {
    final pulled = i.kind == Kind.coin && on('magnet') && i.z < 7 && i.z > -1;
    if (pulled) {
      final f = min(1.0, dt * 12);
      i.x += (x - i.x) * f;
      i.y += (y - i.y) * f;
      i.z -= i.z * f;
    }
    final reach = i.z.abs() < 0.7 &&
        (i.x - x).abs() < 0.6 &&
        (on('rocket') || pulled || (i.y - y).abs() < 1.2);
    if (!reach) return;
    items.remove(i);
    if (i.kind == Kind.coin) {
      coins += multiplier;
    } else {
      use(i.tool);
    }
  }

  void _collide(Item o) {
    if (invulnerable > 0 || on('rocket')) return;
    if (o.z > 0.25 || o.z + o.len < -0.25 || (o.lane - x).abs() > 0.6) return;
    final height = slide > 0 ? 0.8 : 1.7;
    final hit = switch (o.kind) {
      Kind.low => y < 0.6,
      Kind.high => y + height > 1.05 && y < 1.7,
      _ => true,
    };
    if (!hit) return;

    // اصطدام جانبي بجدار: تعثر ويقترب الشرطي
    final side = o.kind == Kind.wall &&
        o.z < -0.35 &&
        lane == o.lane &&
        prevLane != o.lane;
    if (side && stumble <= 0) {
      lane = prevLane;
      stumble = 6;
      invulnerable = 0.35;
      return;
    }
    if (on('shield')) {
      active.remove('shield');
      items.remove(o);
      invulnerable = 1;
      return;
    }
    over = true;
    slide = 0;
  }

  void _spawn() {
    const z = 55.0;
    final free = _rng.nextInt(3) - 1;
    var longest = 0.5;
    for (var l = -1; l <= 1; l++) {
      if (l == free || _rng.nextDouble() > 0.75) continue;
      final kind = Kind.values[_rng.nextInt(3)];
      final len = kind == Kind.wall ? 3.0 + _rng.nextInt(4) : 0.5;
      longest = max(longest, len);
      items.add(Item(kind, l, z, len: len));
    }
    if (_rng.nextDouble() < 0.09) {
      final t = tools[_rng.nextInt(tools.length)];
      items.add(Item(Kind.pickup, free, z, y: 0.4, tool: t.id));
    } else if (_rng.nextDouble() < 0.8) {
      for (var n = 0; n < 5; n++) {
        items.add(Item(Kind.coin, free, z + n * 1.3, y: 0.4));
      }
    }
    _toNext = longest + 6 + speed * 0.6;
  }
}

/// رسم المكعبات بمنظور ثلاثي الأبعاد.
class Voxel {
  final Canvas canvas;
  final Size size;
  Voxel(this.canvas, this.size);

  static const depth = 4.0;
  double get unit => min(size.width * 0.27, size.height * 0.17);
  double get horizon => size.height * 0.32;
  double get camHeight => (size.height * 0.76 - horizon) / unit;

  Offset project(double x, double y, double z) {
    final s = unit * depth / (z + depth);
    return Offset(size.width / 2 + x * s, horizon + (camHeight - y) * s);
  }

  void quad(List<Offset> p, Color c) =>
      canvas.drawPath(Path()..addPolygon(p, true), Paint()..color = c);

  static Color shade(Color c, double f) =>
      Color.lerp(c, Colors.black, f) ?? c;

  void box(double x0, double x1, double y0, double y1, double z0, double z1,
      Color c) {
    if (z1 < -depth + 0.8) return;
    z0 = max(z0, -depth + 0.8);
    if (x0 > 0) {
      quad([project(x0, y0, z0), project(x0, y1, z0), project(x0, y1, z1),
        project(x0, y0, z1)], shade(c, 0.35));
    }
    if (x1 < 0) {
      quad([project(x1, y0, z0), project(x1, y1, z0), project(x1, y1, z1),
        project(x1, y0, z1)], shade(c, 0.35));
    }
    if (y1 < camHeight) {
      quad([project(x0, y1, z0), project(x1, y1, z0), project(x1, y1, z1),
        project(x0, y1, z1)], Color.lerp(c, Colors.white, 0.18) ?? c);
    }
    quad([project(x0, y0, z0), project(x1, y0, z0), project(x1, y1, z0),
      project(x0, y1, z0)], c);
  }

  /// شخصية مكعبة تُرى من الخلف.
  void hero(Skin s, double x, double y, double z, double t,
      {bool slide = false, bool police = false}) {
    final swing = sin(t * 14) * 0.12;
    void b(double dx, double w, double y0, double y1, Color c,
            [double dz = 0, double d = 0.24]) =>
        box(x + dx - w / 2, x + dx + w / 2, y + y0, y + y1, z + dz,
            z + dz + d, c);

    if (slide) {
      b(0, 0.5, 0, 0.28, s.legs, -0.1, 0.5);
      b(0, 0.55, 0.28, 0.55, s.body);
      b(0, 0.44, 0.52, 0.82, s.head);
      return;
    }
    b(-0.13, 0.2, max(0.0, swing), 0.6, s.legs, swing);
    b(0.13, 0.2, max(0.0, -swing), 0.6, s.legs, -swing);
    b(-0.35, 0.16, 0.62, 1.2, s.arms, -swing);
    b(0.35, 0.16, 0.62, 1.2, s.arms, swing);
    b(0, 0.52, 0.6, 1.22, s.body);
    b(0, 0.46, 1.22, 1.68, s.head);
    if (police) {
      b(0, 0.54, 1.62, 1.72, const Color(0xFF0D1B4C), -0.04, 0.32);
      b(0, 0.4, 1.72, 1.88, const Color(0xFF16307A));
      b(0, 0.12, 1.74, 1.84, s.accent, -0.03, 0.02);
      b(0, 0.48, 1.4, 1.48, s.accent, -0.02, 0.02);
      b(0, 0.3, 0.95, 1.05, s.accent, -0.02, 0.02);
      return;
    }
    switch (s.hat) {
      case 0:
        b(0, 0.54, 1.6, 1.8, s.accent, -0.04, 0.32);
      case 1:
        b(0, 0.5, 1.46, 1.56, s.accent, -0.03, 0.3);
      case 2:
        b(0, 0.05, 1.68, 1.9, s.arms);
        b(0, 0.14, 1.88, 2.0, s.accent);
      case 3:
        b(0, 0.54, 1.5, 1.76, s.body, -0.04, 0.32);
        b(0, 0.2, 0.8, 1.05, s.accent, -0.02, 0.02);
      case 4:
        b(0, 0.46, 1.68, 1.76, s.accent);
        for (final dx in const [-0.18, 0.0, 0.18]) {
          b(dx, 0.1, 1.76, 1.9, s.accent);
        }
    }
  }
}

class SkinPainter extends CustomPainter {
  final Skin skin;
  SkinPainter(this.skin);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.height / 2.2;
    canvas.save();
    canvas.translate(size.width / 2, size.height * 0.95);
    void r(double cx, double w, double y0, double y1, Color c) {
      final rect =
          Rect.fromLTRB((cx - w / 2) * s, -y1 * s, (cx + w / 2) * s, -y0 * s);
      canvas.drawRect(rect, Paint()..color = c);
      canvas.drawRect(
          rect,
          Paint()
            ..style = PaintingStyle.stroke
            ..color = Colors.black45);
    }

    r(-0.13, 0.22, 0, 0.6, skin.legs);
    r(0.13, 0.22, 0, 0.6, skin.legs);
    r(-0.36, 0.18, 0.6, 1.2, skin.arms);
    r(0.36, 0.18, 0.6, 1.2, skin.arms);
    r(0, 0.54, 0.6, 1.22, skin.body);
    r(0, 0.5, 1.22, 1.7, skin.head);
    r(-0.11, 0.1, 1.42, 1.5, skin.accent);
    r(0.11, 0.1, 1.42, 1.5, skin.accent);
    if (skin.hat == 2) {
      r(0, 0.06, 1.7, 1.92, skin.arms);
      r(0, 0.14, 1.9, 2.02, skin.accent);
    } else if (skin.hat == 4) {
      r(0, 0.5, 1.7, 1.8, skin.accent);
      for (final dx in const [-0.2, 0.0, 0.2]) {
        r(dx, 0.1, 1.8, 1.96, skin.accent);
      }
    } else {
      r(0, 0.58, 1.6, 1.82, skin.hat == 3 ? skin.body : skin.accent);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(SkinPainter old) => old.skin != skin;
}

const _police = Skin('police', 'الشرطي', 0, 0, Color(0xFFC99A72),
    Color(0xFF1D3F9E), Color(0xFF16307A), Color(0xFF101C45),
    Color(0xFF39FF6A), 0);

class WorldPainter extends CustomPainter {
  final Game g;
  final Skin skin;
  WorldPainter(this.g, this.skin) : super(repaint: g);

  @override
  void paint(Canvas canvas, Size size) {
    final v = Voxel(canvas, size);
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF020806), Color(0xFF0E3B24)],
          ).createShader(Offset.zero & size));

    // مطر الشيفرة في سماء عالم الهاكر
    final rain = Paint();
    for (var c = 0; c < 22; c++) {
      final px = size.width * (c + 0.5) / 22;
      final head =
          (g.time * (40 + (c * 37) % 60) + c * 91) % (v.horizon + 80);
      for (var k = 0; k < 6; k++) {
        final py = head - k * 12;
        if (py < 0 || py > v.horizon) continue;
        rain.color = const Color(0xFF39FF6A).withValues(alpha: 0.7 - k * 0.11);
        canvas.drawRect(Rect.fromLTWH(px, py, 4, 8), rain);
      }
    }

    canvas.drawRect(
        Rect.fromLTRB(0, v.horizon, size.width, size.height),
        Paint()..color = const Color(0xFF0A1F12));

    const far = 55.0, near = -3.0;
    v.quad([v.project(-1.6, 0, near), v.project(1.6, 0, near),
      v.project(1.6, 0, far), v.project(-1.6, 0, far)],
        const Color(0xFF1B2B22));
    final line = Paint()
      ..color = const Color(0xFF39FF6A).withValues(alpha: 0.35)
      ..strokeWidth = 2;
    for (final lx in const [-1.5, -0.5, 0.5, 1.5]) {
      canvas.drawLine(v.project(lx, 0, near), v.project(lx, 0, far), line);
    }
    for (var z = far - g.distance % 2; z > near; z -= 2) {
      canvas.drawLine(v.project(-1.5, 0, z), v.project(1.5, 0, z), line);
    }

    // أبراج الخوادم على الجانبين
    final first = (g.distance / 5).floor();
    for (var n = 11; n >= 0; n--) {
      final id = first + n;
      final z = id * 5 - g.distance;
      for (final side in const [-1, 1]) {
        final h = 1.0 + ((id * 7 + side * 3) % 5) * 0.55;
        final x0 = side < 0 ? -3.4 : 2.2;
        v.box(x0, x0 + 1.2, 0, h, z, z + 3.5,
            id.isEven ? const Color(0xFF14352A) : const Color(0xFF1E2A44));
        final lx = side < 0 ? x0 + 1.2 : x0;
        for (var ly = 0.3; ly < h - 0.2; ly += 0.55) {
          if (z + 1 > -2) {
            v.quad([v.project(lx, ly, z + 0.6), v.project(lx, ly + 0.18, z + 0.6),
              v.project(lx, ly + 0.18, z + 1.2), v.project(lx, ly, z + 1.2)],
                const Color(0xFF39FF6A));
          }
        }
      }
    }

    final sorted = [...g.items]..sort((a, b) => b.z.compareTo(a.z));
    var playerDrawn = false;
    void player() {
      playerDrawn = true;
      // ظل
      canvas.drawOval(
          Rect.fromCenter(
              center: v.project(g.x, 0, 0.1),
              width: v.unit * 0.65,
              height: v.unit * 0.15),
          Paint()..color = Colors.black45);
      if (g.invulnerable <= 0 || (g.time * 12).floor().isEven) {
        v.hero(skin, g.x, g.y, 0, g.over || g.y > 0 ? 0.0 : g.time,
            slide: g.slide > 0 && g.y <= 0);
      }
      if (g.on('rocket')) {
        v.box(g.x - 0.15, g.x + 0.15, g.y + 0.6, g.y + 1.2, -0.2, 0,
            const Color(0xFFB968FF));
        v.box(g.x - 0.08, g.x + 0.08, g.y + 0.25, g.y + 0.6, -0.15, -0.05,
            const Color(0xFFFF9D2E));
      }
      if (g.on('shield')) {
        canvas.drawCircle(
            v.project(g.x, g.y + 0.9, 0),
            v.unit * 0.75,
            Paint()
              ..color = const Color(0xFF3FA9F5).withValues(alpha: 0.3));
      }
    }

    for (final i in sorted) {
      if (!playerDrawn && i.z < 0) player();
      if (i.z > far) continue;
      final x = i.x, z = i.z;
      switch (i.kind) {
        case Kind.low:
          v.box(x - 0.42, x + 0.42, 0, 0.6, z, z + i.len,
              const Color(0xFF9B5B2E));
          v.box(x - 0.42, x + 0.42, 0.6, 0.7, z, z + i.len,
              const Color(0xFFFFC107));
        case Kind.high:
          for (final px in [x - 0.44, x + 0.36]) {
            v.box(px, px + 0.08, 0, 1.05, z, z + 0.15, const Color(0xFF777F88));
          }
          v.box(x - 0.46, x + 0.46, 1.05, 1.7, z, z + i.len,
              const Color(0xFFD7263D));
        case Kind.wall:
          for (var k = i.len.round() - 1; k >= 0; k--) {
            v.box(x - 0.44, x + 0.44, 0, 2.1, z + k, z + k + 0.96,
                k.isEven ? const Color(0xFF5B3A8E) : const Color(0xFF6D48A8));
          }
          v.box(x - 0.28, x + 0.28, 1.3, 1.6, z - 0.01, z,
              const Color(0xFF39FF6A));
        case Kind.coin:
          final w = 0.04 + 0.12 * cos(g.time * 5).abs();
          v.box(x - w, x + w, i.y + 0.15, i.y + 0.47, z, z + 0.08,
              const Color(0xFFFFD23F));
        case Kind.pickup:
          final t = tools.firstWhere((t) => t.id == i.tool);
          final bob = i.y + sin(g.time * 4) * 0.1;
          v.box(x - 0.25, x + 0.25, bob, bob + 0.5, z, z + 0.4, t.color);
          v.box(x - 0.08, x + 0.08, bob + 0.17, bob + 0.33, z - 0.01, z,
              Colors.white);
      }
    }
    if (!playerDrawn) player();

    // الشرطي الهاكر: لا يمكن هزيمته
    if (g.chaserZ > -2.2) {
      final side = g.over ? 0.45 : (g.x > 0.5 ? -0.55 : 0.55);
      v.hero(_police, g.x + side, 0, g.chaserZ, g.time, police: true);
    }
  }

  @override
  bool shouldRepaint(WorldPainter old) => old.g != g || old.skin != skin;
}

class GameScreen extends StatefulWidget {
  final Store store;
  const GameScreen(this.store, {super.key});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  Game game = Game();
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  Offset _drag = Offset.zero;
  bool _swiped = false, _revived = false, _busy = false, _wasOver = false;
  int _banked = 0;

  Store get store => widget.store;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker((elapsed) {
      final dt = (elapsed - _last).inMicroseconds / 1e6;
      _last = elapsed;
      game.update(dt.clamp(0.0, 0.05));
      if (game.over && !_wasOver) {
        _wasOver = true;
        _bank();
      }
    })
      ..start();
  }

  void _bank() {
    store.bank(game.coins - _banked, game.score.floor());
    _banked = game.coins;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && !game.over) _pause(true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    game.dispose();
    super.dispose();
  }

  void _pause(bool value) {
    setState(() => game.paused = value);
  }

  void _exit() {
    _bank();
    Navigator.pop(context);
  }

  void _restart() {
    final old = game;
    setState(() {
      game = Game();
      _revived = false;
      _wasOver = false;
      _banked = 0;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  Future<void> _revive() async {
    setState(() => _busy = true);
    final ok = await Ads.reward(context);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) {
        _revived = true;
        _wasOver = false;
        game.revive();
      }
    });
  }

  void _swipe(DragUpdateDetails d) {
    if (_swiped) return;
    _drag += d.delta;
    if (_drag.distance < 24) return;
    _swiped = true;
    if (_drag.dx.abs() > _drag.dy.abs()) {
      game.move(_drag.dx > 0 ? 1 : -1);
    } else if (_drag.dy < 0) {
      game.jump();
    } else {
      game.duck();
    }
  }

  Widget _tool(Tool t) {
    final left = game.active[t.id] ?? 0;
    final count = store.inventory[t.id] ?? 0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Badge(
        label: Text('$count'),
        child: IconButton.filled(
          tooltip: t.name,
          style: IconButton.styleFrom(
              backgroundColor: left > 0 ? t.color : Colors.black54),
          icon: left > 0
              ? Text('${left.ceil()}')
              : Icon(t.icon, color: t.color),
          onPressed: left > 0 || count == 0 || game.paused
              ? null
              : () {
                  if (store.useTool(t.id)) game.use(t.id);
                },
        ),
      ),
    );
  }

  Widget _panel(String title, List<Widget> children) => Container(
        color: Colors.black54,
        alignment: Alignment.center,
        child: SingleChildScrollView(
          child: Card(
            margin: const EdgeInsets.all(24),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: SizedBox(
                width: 260,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 24, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    ...children,
                  ],
                ),
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (game.over || game.paused) {
          _exit();
        } else {
          _pause(true);
        }
      },
      child: Scaffold(
        body: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: (_) {
            _drag = Offset.zero;
            _swiped = false;
          },
          onPanUpdate: _swipe,
          child: Stack(fit: StackFit.expand, children: [
            CustomPaint(painter: WorldPainter(game, store.skin)),
            SafeArea(
              child: ListenableBuilder(
                listenable: game,
                builder: (context, _) => Column(children: [
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Row(children: [
                      IconButton.filledTonal(
                          onPressed: game.over ? null : () => _pause(true),
                          icon: const Icon(Icons.pause)),
                      const Spacer(),
                      Chip(label: Text('النقاط: ${game.score.floor()}')),
                      const SizedBox(width: 8),
                      Chip(
                        avatar: const Icon(Icons.monetization_on,
                            color: Color(0xFFFFD23F)),
                        label: Text('${game.coins}'),
                      ),
                    ]),
                  ),
                  const Spacer(),
                  if (!game.over)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: tools.map(_tool).toList()),
                    ),
                ]),
              ),
            ),
            ListenableBuilder(
              listenable: game,
              builder: (context, _) {
                if (game.over) {
                  return _panel('أمسك بك الشرطي الهاكر!', [
                    Text(
                      'النقاط: ${game.score.floor()}\nالعملات: ${game.coins}\nأفضل نتيجة: ${store.best}',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    if (!_revived)
                      FilledButton.icon(
                        onPressed: _busy ? null : _revive,
                        icon: const Icon(Icons.ondemand_video),
                        label: const Text('أكمل بمشاهدة إعلان'),
                      ),
                    FilledButton.tonal(
                        onPressed: _busy ? null : _restart,
                        child: const Text('العب من جديد')),
                    TextButton(
                        onPressed: _busy ? null : _exit,
                        child: const Text('القائمة الرئيسية')),
                  ]);
                }
                if (game.paused) {
                  return _panel('إيقاف مؤقت', [
                    FilledButton(
                        onPressed: () => _pause(false),
                        child: const Text('متابعة')),
                    TextButton(
                        onPressed: _exit,
                        child: const Text('القائمة الرئيسية')),
                  ]);
                }
                return const SizedBox.shrink();
              },
            ),
          ]),
        ),
      ),
    );
  }
}
