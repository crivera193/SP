import 'dart:math' as math;
import 'dart:ui';

/// GOTest's 30 m field and swipe gesture, with wind-relative linear drag.
class FootballShot {
  FootballShot(this.dx, this.dy, this.wind, this.wet, {this.bendSlope = 0});
  final int dx, dy;
  final double wind, wet, bendSlope;
  static const centers = [-15.0, -5.0, 5.0, 15.0];
  static const halfWidth = 4.2, top = 12.0;
  double get drag => .30 / (1 + wet);
  double get power => (-dy / 240).clamp(0, 1);
  double get vz => (17 + 15 * power) / (1 + wet);
  double get vx => vz * (dx / -dy).clamp(-.75, .75);
  double travel(double t) => (1 - math.exp(-drag * t)) / drag;
  double z(double t) => vz * travel(t);
  double x(double t) {
    final f = travel(t);
    final depth = vz * f;
    // Start on the finger's initial heading. The bend accumulates with
    // distance, reaching the server-graded effective heading at 30 metres.
    return vx * f + wind * (t - f) - bendSlope * depth * (1 - depth / 30);
  }

  double h(double t) =>
      1 + .44 * vz * travel(t) - 9.81 * (t - travel(t)) / drag;
  double get crossingTime => -math.log(1 - drag * 30 / vz) / drag;
  double get endTime {
    final cross = crossingTime;
    if (h(cross) > 0) return cross;
    var lo = 0.0, hi = cross;
    for (var i = 0; i < 18; i++) {
      final mid = (lo + hi) / 2;
      if (h(mid) > 0) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return hi;
  }

  int get goal {
    final t = crossingTime;
    if (h(t) < 3.18 || h(t) > 11.82) return -1;
    return centers.indexWhere((c) => (x(t) - c).abs() < 4.02);
  }

  static Offset project(double x, double z, double h) {
    final scale = 420 / (z + 18);
    return Offset(200 + x * scale, 240 + (12 - h) * scale);
  }

  static double rotation(double t) => t * math.pi * 3;
}

/// Samples a single stroke in the field's fixed logical coordinates.
class FootballFlick {
  FootballFlick(this.start, Duration time) : _end = start {
    _recent.add((time, start.dy));
  }
  final Offset start;
  Offset _end;
  double _twiceArea = 0;
  final _recent = <(Duration, double)>[];
  Duration get lastSample => _recent.last.$1;

  void sample(Offset position, Duration time) {
    final prev = _end - start, next = position - start;
    // Signed area between the sampled path and its chord. Collinear samples
    // contribute zero regardless of the touchscreen's reporting frequency.
    _twiceArea += prev.dx * next.dy - prev.dy * next.dx;
    _end = position;
    if (time <= lastSample) {
      _recent.last = (lastSample, position.dy);
      return;
    }
    _recent.add((time, position.dy));
    final cutoff = time - const Duration(milliseconds: 120);
    while (_recent.length > 2 && _recent[1].$1 <= cutoff) {
      _recent.removeAt(0);
    }
  }

  double _releaseSpeed(Duration now) {
    final cutoff = now - const Duration(milliseconds: 120);
    if (lastSample <= cutoff) return 0;
    var i = 0;
    while (i + 1 < _recent.length && _recent[i + 1].$1 <= cutoff) {
      i++;
    }
    var (time, y) = _recent[i];
    if (time < cutoff && i + 1 < _recent.length) {
      final (nextTime, nextY) = _recent[i + 1];
      final fraction =
          ((cutoff - time).inMicroseconds / (nextTime - time).inMicroseconds)
              .clamp(0, 1);
      y += (nextY - y) * fraction;
      time = cutoff;
    }
    final seconds = math.max(.04, (now - time).inMicroseconds / 1e6);
    return math.max(0, (y - _end.dy) / seconds);
  }

  FootballShot? shot(Duration now, double wind, double wet) {
    final delta = _end - start;
    final forward = -delta.dy.round();
    if (forward < 45 || forward > 650 || delta.dx.abs() > 400) return null;
    final boost = 55 * ((_releaseSpeed(now) - 350) / 1000).clamp(0, 1);
    final impulse = math.max(forward, math.min(240, forward + boost.round()));
    final aim = (delta.dx / forward).clamp(-.75, .75);
    final area = _twiceArea / (forward * forward);
    final bend = area.sign * (area.abs() - .035).clamp(0, .22) * 1.3;
    final heading = (aim + bend).clamp(-.75, .75);
    final dx = (heading * impulse).round().clamp(-400, 400);
    final effective = (dx / impulse).clamp(-.75, .75);
    return FootballShot(
      dx,
      -impulse,
      wind,
      wet,
      bendSlope: bend == 0 ? 0 : effective - aim,
    );
  }
}
