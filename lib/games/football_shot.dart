import 'dart:math' as math;
import 'dart:ui';

/// GOTest's 30 m field and swipe gesture, with wind-relative linear drag.
class FootballShot {
  FootballShot(this.dx, this.dy, this.wind, this.wet);
  final int dx, dy;
  final double wind, wet;
  static const centers = [-15.0, -5.0, 5.0, 15.0];
  static const halfWidth = 4.2, top = 12.0;
  double get drag => .30 / (1 + wet);
  double get vz => (17 + 15 * (-dy / 240).clamp(0, 1)) / (1 + wet);
  double get vx => vz * (dx / -dy).clamp(-.75, .75);
  double travel(double t) => (1 - math.exp(-drag * t)) / drag;
  double z(double t) => vz * travel(t);
  double x(double t) => vx * travel(t) + wind * (t - travel(t));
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
