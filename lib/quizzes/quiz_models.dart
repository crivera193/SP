import 'package:flutter/foundation.dart';
import '../games/game_spot.dart';
import '../map/campus_geography.dart';
import '../teams/game_team.dart';
import '../trainer/stop_badges.dart';

/// Adapted from GOTest's live point catalog; SP owns the schema and team data.
@immutable
class QuizLocation extends GameSpot {
  static const supportedAnimations = {
    'horse',
    'plant',
    'cats',
    'duck',
    'butterfly',
    'stained-glass',
  };

  QuizLocation.fromJson(Map<String, dynamic> j)
    : description = j['description'] as String,
      animation = j['animation'] as String,
      artOffsets = List.unmodifiable(
        (j['art_offsets'] as List).map(
          (o) => CampusPoint(
            (o['longitude'] as num).toDouble(),
            (o['latitude'] as num).toDouble(),
          ),
        ),
      ),
      owner = j['owner'] == null
          ? null
          : GameTeam.fromJson(Map<String, dynamic>.from(j['owner'] as Map)),
      capturerNumber = j['capturer_number'] as int?,
      capturerHandle = j['capturer_handle'] as String?,
      hp = (j['hp'] as num?)?.toDouble(),
      maxHp = (j['max_hp'] as num?)?.toDouble(),
      friendly = j['friendly'] == true,
      scores = List.unmodifiable(
        (j['scores'] as List).map(
          (s) => TeamScore.fromJson(Map<String, dynamic>.from(s as Map)),
        ),
      ),
      revision = j['revision'] as int,
      super(
        id: j['id'] as String,
        name: j['name'] as String,
        point: CampusPoint(
          (j['longitude'] as num).toDouble(),
          (j['latitude'] as num).toDouble(),
        ),
        gameId: 'quiz',
        enabled: j['enabled'] as bool,
        entryMeters: (j['entry_meters'] as num).toDouble(),
        exitMeters: (j['exit_meters'] as num).toDouble(),
        attackMeters: (j['entry_meters'] as num).toDouble(),
      ) {
    if (id.isEmpty ||
        name.trim().isEmpty ||
        !point.latitude.isFinite ||
        point.latitude.abs() > 90 ||
        !point.longitude.isFinite ||
        point.longitude.abs() > 180 ||
        !entryMeters.isFinite ||
        !exitMeters.isFinite ||
        entryMeters <= 0 ||
        exitMeters <= entryMeters ||
        !supportedAnimations.contains(animation) ||
        artOffsets.isEmpty ||
        artOffsets.length > 8 ||
        artOffsets.any(
          (o) =>
              !o.longitude.isFinite ||
              !o.latitude.isFinite ||
              o.longitude.abs() > .001 ||
              o.latitude.abs() > .001,
        )) {
      throw const FormatException('Invalid quiz location.');
    }
  }
  final int? capturerNumber;
  final String? capturerHandle;
  final double? hp, maxHp;
  final bool friendly;
  final String description, animation;
  final GameTeam? owner;
  final List<TeamScore> scores;
  final int revision;
  final List<CampusPoint> artOffsets;
  List<CampusPoint> get markerPoints => [
    for (final o in artOffsets)
      CampusPoint(point.longitude + o.longitude, point.latitude + o.latitude),
  ];
}

class TeamScore {
  TeamScore.fromJson(Map<String, dynamic> j)
    : team = GameTeam.fromJson(Map<String, dynamic>.from(j['team'] as Map)),
      correct = j['correct'] as int,
      points = j['points'] as int {
    if (correct < 0 || points < 0) {
      throw const FormatException('Invalid quiz score.');
    }
  }
  final GameTeam team;
  final int correct, points;
}

class QuizAttempt {
  QuizAttempt.fromJson(Map<String, dynamic> j)
    : id = j['id'] as String,
      football = j['football'] == true,
      choices = List<String>.unmodifiable(j['choices'] as List? ?? const []),
      wind = (j['wind'] as num?)?.toDouble() ?? 0,
      wet = (j['wet'] as num?)?.toDouble() ?? 0,
      hitGoal = j['hit_goal'] as int?,
      kickLevel = j['kick_level'] as int?,
      questionNumber = j['question_number'] as int?,
      roundSize = j['round_size'] as int?,
      xpGain = j['xp_gain'] as int?,
      damage = (j['damage'] as num?)?.toDouble(),
      deadline = DateTime.tryParse(j['deadline'] as String? ?? ''),
      timedOut = j['timed_out'] == true,
      badgeEarned = j['badge_earned'] == true,
      duckSticker = j['duck_sticker'] == null
          ? null
          : StopBadge.fromJson(
              Map<String, dynamic>.from(j['duck_sticker'] as Map),
            ),
      captured = j['captured'] == true,
      prompt = j['prompt'] as String? ?? '',
      status = j['status'] as String,
      correct = j['correct'] as bool?,
      selected = j['selected'] as bool?,
      awardedPoints = j['awarded_points'] as int?,
      rewardLevel = j['reward_level'] as int?,
      serverNow = DateTime.parse(j['server_now'] as String),
      retryAt = j['retry_at'] == null
          ? null
          : DateTime.parse(j['retry_at'] as String),
      location = QuizLocation.fromJson(
        Map<String, dynamic>.from(j['location'] as Map),
      ) {
    if ((questionNumber == null) != (roundSize == null) ||
        (hasRound &&
            (roundSize! < 4 ||
                questionNumber! < 1 ||
                questionNumber! > roundSize!))) {
      throw const FormatException('Invalid quiz round.');
    }
    if (football &&
        (((active || answered) &&
                (choices.length != 4 || choices.toSet().length != 4)) ||
            (answered &&
                (hitGoal == null ||
                    hitGoal! < -1 ||
                    hitGoal! > 3 ||
                    xpGain == null ||
                    xpGain! < 0)) ||
            kickLevel == null ||
            !wind.isFinite ||
            wet < 0 ||
            !wet.isFinite)) {
      throw const FormatException('Invalid football attempt.');
    }
    if (answered &&
        (correct == null ||
            awardedPoints == null ||
            rewardLevel == null ||
            rewardLevel! < 1 ||
            (correct! ? awardedPoints! <= 0 : awardedPoints != 0))) {
      throw const FormatException('Invalid quiz reward receipt.');
    }
  }
  final int? questionNumber, roundSize;
  bool get hasRound => questionNumber != null && roundSize != null;
  bool get lastQuestion => hasRound && questionNumber == roundSize;
  bool get finished => lastQuestion || captured;
  final bool football, captured, timedOut, badgeEarned;
  final StopBadge? duckSticker;
  final double? damage;
  final DateTime? deadline;
  final List<String> choices;
  final double wind, wet;
  final int? hitGoal, kickLevel, xpGain;
  final String id, prompt, status;
  final bool? correct, selected;
  final int? awardedPoints, rewardLevel;
  final DateTime serverNow;
  final DateTime? retryAt;
  final QuizLocation location;
  bool get answered => status == 'answered';
  bool get active => status == 'active';
  bool get generating => status == 'generating';
}
