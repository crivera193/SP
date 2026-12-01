import 'package:geolocator/geolocator.dart';
import '../map/campus_fix.dart';

class QuizPlayArea {
  CampusFix? _fix;
  CampusFix? get currentFix => _fix;

  void accept(CampusFix next) {
    final point = next.point;
    if (!point.latitude.isFinite ||
        point.latitude.abs() > 90 ||
        !point.longitude.isFinite ||
        point.longitude.abs() > 180 ||
        (_fix != null && next.timestamp.isBefore(_fix!.timestamp))) {
      return;
    }
    _fix = next;
  }

  String? get unavailableReason {
    final point = _fix?.point;
    if (point == null) {
      return gameLocationMessage;
    }
    final meters = Geolocator.distanceBetween(
      26.30546,
      -98.17525,
      point.latitude,
      point.longitude,
    );
    return meters <= 50000
        ? null
        : 'Quiz stops are playable within 50 km of the Edinburg campus.';
  }
}
