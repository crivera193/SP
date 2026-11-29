import 'dart:math' as math;
import 'dart:ui';
import 'package:flame/game.dart';
import 'package:flutter/material.dart'
    show
        Alignment,
        Colors,
        TextPainter,
        TextSpan,
        TextStyle,
        FontWeight,
        TextAlign,
        LinearGradient;
import 'football_shot.dart';

class FreeKickGame extends FlameGame {
  FreeKickGame(this.wind, this.wet, this.onKick);
  final double wind, wet;
  final void Function(int, int) onKick;
  FootballFlick? _flick;
  double _idleSeconds = 0;
  FootballShot? _shot;
  double _time = 0, _weatherTime = 0;
  bool locked = false;
  @override
  Color backgroundColor() => const Color(0x00000000);

  Offset logical(Offset p) =>
      Offset(p.dx * 400 / size.x, 160 + p.dy * 450 / size.y);
  bool start(Offset p, Duration time) {
    if (locked ||
        _shot != null ||
        (logical(p) - FootballShot.project(0, 0, 1)).distance > 95) {
      return false;
    }
    _flick = FootballFlick(logical(p), time);
    _idleSeconds = 0;
    return true;
  }

  void move(Offset p, Duration time) {
    _flick?.sample(logical(p), time);
    _idleSeconds = 0;
  }

  void resetShot() {
    _shot = null;
    locked = false;
  }

  void cancel() {
    _flick = null;
  }

  void release(Offset p, Duration time) {
    final flick = _flick;
    cancel();
    if (flick == null || locked) return;
    flick.sample(logical(p), time);
    _shot = flick.shot(time, wind, wet);
    _time = 0;
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (_flick != null) _idleSeconds += dt;
    _weatherTime = (_weatherTime + dt) % 1200;
    final shot = _shot;
    if (shot == null) return;
    _time += dt;
    if (_time >= shot.endTime) {
      _time = shot.endTime;
      if (!locked) {
        locked = true;
        onKick(shot.dx, shot.dy);
      }
    }
  }

  void text(
    Canvas c,
    String value,
    Rect rect, {
    double font = 15,
    Color color = Colors.white,
    bool bold = false,
  }) {
    final p = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: font,
          color: color,
          fontWeight: bold ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    )..layout(minWidth: rect.width, maxWidth: rect.width);
    p.paint(c, Offset(rect.left, rect.center.dy - p.height / 2));
  }

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    final c = canvas;
    c.save();
    c.clipRect(Rect.fromLTWH(0, 0, size.x, size.y));
    c.scale(size.x / 400, size.y / 450);
    c.translate(0, -160);
    // Stadium artwork sits behind this transparent Flame surface.
    final turf = const Rect.fromLTRB(0, 282, 400, 610);
    c.drawRect(
      turf,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xff384b2b), Color(0xff275c42), Color(0xff153d32)],
        ).createShader(turf),
    );
    for (var z = 0.0; z < 90; z += 5) {
      final y = FootballShot.project(0, z, 0).dy;
      final nextY = FootballShot.project(0, z + 5, 0).dy;
      if (z % 10 == 0) {
        c.drawRect(
          Rect.fromLTRB(0, nextY, 400, y),
          Paint()..color = const Color(0x0cdef7ae),
        );
      }
      c.drawLine(
        Offset(0, y),
        Offset(400, y),
        Paint()
          ..color = const Color(0x7fcfe3c5)
          ..strokeWidth = z % 10 == 0 ? 1.5 : .65,
      );
      for (final side in [-1, 1]) {
        final hash = FootballShot.project(side * 7.0, z, 0);
        c.drawLine(
          hash,
          hash + Offset(32 / (z + 10) * side, 0),
          Paint()
            ..color = const Color(0x99ffffff)
            ..strokeWidth = 1.5,
        );
      }
    }
    for (final x in [-23.0, 23.0]) {
      c.drawLine(
        FootballShot.project(x, 0, 0),
        FootballShot.project(x, 80, 0),
        Paint()
          ..color = Colors.white
          ..strokeWidth = 3,
      );
    }
    if (wet > .005) {
      final rain = Paint()
        ..color = const Color(0x888fc6df)
        ..strokeWidth = 1.2;
      for (var i = 0; i < (12 + wet * 360).round(); i++) {
        final a = Offset(
          (i * 73 + wind * _weatherTime * 9) % 400,
          (i * 47 + _weatherTime * 160) % 590,
        );
        c.drawLine(a, a + Offset(wind * .4, 8), rain);
      }
    }
    for (var i = 0; i < 4; i++) {
      final x = FootballShot.centers[i];
      final left = FootballShot.project(
            x - FootballShot.halfWidth,
            30,
            FootballShot.top,
          ),
          right = FootballShot.project(
            x + FootballShot.halfWidth,
            30,
            FootballShot.top,
          );
      final bar = FootballShot.project(x, 30, 3),
          base = FootballShot.project(x, 30, 0);
      final paint = Paint()
        ..color = const Color(0xffffd37e)
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round;
      c.drawLine(base, bar, paint);
      c.drawLine(Offset(left.dx, bar.dy), Offset(right.dx, bar.dy), paint);
      c.drawLine(left, Offset(left.dx, bar.dy), paint);
      c.drawLine(right, Offset(right.dx, bar.dy), paint);
      final box = Rect.fromLTRB(
        left.dx + 3,
        left.dy + 4,
        right.dx - 3,
        bar.dy - 4,
      );
      c.drawRRect(
        RRect.fromRectAndRadius(box, const Radius.circular(5)),
        Paint()..color = const Color(0xd815282b),
      );
      text(
        c,
        String.fromCharCode(65 + i),
        box.deflate(3),
        font: 24,
        bold: true,
      );
    }
    final flick = _flick;
    final preview = flick?.shot(
      flick.lastSample + Duration(microseconds: (_idleSeconds * 1e6).round()),
      wind,
      wet,
    );
    if (flick != null || _shot != null) {
      final shot = preview;
      if (shot != null) {
        // First half of the flight only; the player still reads the crosswind.
        for (var step = 1; step <= 8; step++) {
          final t = shot.endTime * step / 17;
          final dot = FootballShot.project(shot.x(t), shot.z(t), shot.h(t));
          c.drawCircle(
            dot,
            3.8 - step * .25,
            Paint()..color = const Color(0xfff7e3ab),
          );
        }
      }
      final current = preview ?? _shot;
      final power = current?.power ?? 0.0;
      final bend = current?.bendSlope ?? 0;
      if (bend.abs() > .025) {
        text(
          c,
          bend > 0 ? 'Hook →' : '← Hook',
          const Rect.fromLTWH(140, 537, 120, 24),
          font: 14,
          bold: true,
        );
      }
      final panel = RRect.fromRectAndRadius(
        const Rect.fromLTWH(108, 561, 184, 33),
        const Radius.circular(16),
      );
      c.drawRRect(panel, Paint()..color = const Color(0xed142d2d));
      c.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(120, 575, 84, 5),
          const Radius.circular(3),
        ),
        Paint()..color = const Color(0xff536866),
      );
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(120, 575, 84 * power, 5),
          const Radius.circular(3),
        ),
        Paint()..color = const Color(0xfff7bd6b),
      );
      text(
        c,
        '${(100 * power).round()}% power',
        const Rect.fromLTWH(208, 561, 75, 33),
        font: 12,
        bold: true,
      );
    }
    final shot = _shot;
    final center = shot == null
        ? FootballShot.project(0, 0, 1)
        : FootballShot.project(shot.x(_time), shot.z(_time), shot.h(_time));
    final scale = shot == null ? 1.0 : (18 / (shot.z(_time) + 18));
    if (shot != null) {
      final trail = Path();
      for (var i = 0; i <= 8; i++) {
        final t = math.max(0.0, _time - (8 - i) * .025);
        final pos = FootballShot.project(shot.x(t), shot.z(t), shot.h(t));
        if (i == 0) {
          trail.moveTo(pos.dx, pos.dy);
        } else {
          trail.lineTo(pos.dx, pos.dy);
        }
      }
      c.drawPath(
        trail,
        Paint()
          ..color = const Color(0xa6ffda88)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      );
    }
    final shadow = shot == null
        ? FootballShot.project(0, 0, 0)
        : FootballShot.project(shot.x(_time), shot.z(_time), 0);
    c.drawOval(
      Rect.fromCenter(center: shadow, width: 62 * scale, height: 12 * scale),
      Paint()..color = const Color(0x55001f15),
    );
    if (shot == null) {
      final ring = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = const Color(0x90f4d288);
      c.drawOval(Rect.fromCenter(center: shadow, width: 77, height: 17), ring);
    }
    c.save();
    c.translate(center.dx, center.dy);
    c.rotate(shot == null ? -.15 : FootballShot.rotation(_time));
    c.scale(scale);
    final ball = Path()
      ..moveTo(0, -42)
      ..cubicTo(35, -24, 35, 24, 0, 42)
      ..cubicTo(-35, 24, -35, -24, 0, -42);
    c.drawPath(
      ball,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xff76320f), Color(0xffd88641), Color(0xff793613)],
        ).createShader(const Rect.fromLTWH(-30, -42, 60, 84)),
    );
    c.save();
    c.clipPath(ball);
    for (final y in [-31.0, 25.0]) {
      c.drawRect(
        Rect.fromLTWH(-30, y, 60, 5),
        Paint()..color = const Color(0xffffe8c7),
      );
    }
    for (var y = -36; y <= 36; y += 4) {
      for (var x = -20; x <= 20; x += 4) {
        c.drawCircle(
          Offset(x + .8 * math.sin(y), y.toDouble()),
          .55,
          Paint()..color = const Color(0x55512419),
        );
      }
    }
    c.restore();
    c.drawLine(
      const Offset(0, -20),
      const Offset(0, 20),
      Paint()
        ..color = const Color(0xfffff2cc)
        ..strokeWidth = 3,
    );
    for (var y = -15.0; y <= 15; y += 7.5) {
      c.drawLine(
        Offset(-7, y),
        Offset(7, y),
        Paint()
          ..color = const Color(0xfffff2cc)
          ..strokeWidth = 2,
      );
    }
    c.restore();
    c.restore();
  }
}
