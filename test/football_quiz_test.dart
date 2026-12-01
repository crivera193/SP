import 'package:campus_app/games/football_shot.dart';
import 'package:campus_app/map/campus_fix.dart';
import 'package:campus_app/quizzes/quiz_models.dart';
import 'package:campus_app/quizzes/quiz_repository.dart';
import 'package:campus_app/quizzes/quiz_screen.dart';
import 'package:campus_app/quizzes/quiz_session.dart';
import 'package:campus_app/quizzes/football_field.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'location_quiz_test.dart' as fixtures;

class FootballTransport extends fixtures.QuizTransport
    implements KickRepository {
  (int, int)? received;
  int question = 1;
  bool correct = true;
  bool winningKick = false;
  @override
  Future<QuizAttempt> readAttempt(String id) async => state(true);
  @override
  Future<QuizAttempt> nextQuestion(
    String location,
    String request,
    String previous,
    CampusFix fix,
  ) async {
    question = question == 4 ? 1 : question + 1;
    return state(false);
  }

  QuizAttempt state(bool answered) => QuizAttempt.fromJson({
    'id': 'football-$question',
    'question_number': question,
    'round_size': 4,
    'football': true,
    'kick_level': 16,
    'wind': -8.5,
    'wet': .09,
    'choices': [
      'Spacecraft',
      'Weather balloons',
      'Submarines',
      'Migrating birds',
    ],
    'prompt': 'UTRGV STARGATE antennas are designed to track ____.',
    'status': answered ? 'answered' : 'active',
    'correct': answered ? correct : null,
    'captured': answered && winningKick,
    if (answered && winningKick)
      'duck_sticker': {
        'id': 'hearts',
        'name': 'Hearts Duck',
        'animation': 'duck-hearts',
      },
    'damage': answered ? (correct ? 50.0 : 0) : null,
    'xp_gain': answered
        ? (winningKick
              ? 125
              : correct
              ? 25
              : 0)
        : null,
    'awarded_points': answered ? (correct ? 1 : 0) : null,
    'hit_goal': answered ? 0 : null,
    'reward_level': answered ? 16 : null,
    'server_now': DateTime.now().toIso8601String(),
    'location': {
      ...fixtures.location(
        owner: answered ? 'Blue' : null,
        revision: answered ? 1 : 0,
        points: answered ? 1 : 0,
      ),
      'hp': answered && !winningKick ? 50.0 : 100,
      'max_hp': 100,
    },
  });
  @override
  Future<QuizAttempt> begin(
    String location,
    String request,
    CampusFix fix,
  ) async => state(false);
  @override
  Future<QuizAttempt> kick(
    String attempt,
    String command,
    int dx,
    int dy,
    CampusFix fix,
  ) async {
    received = (dx, dy);
    return state(true);
  }
}

void main() {
  test(
    'crosswind drifts downwind, rain reduces range, and power compensates',
    () {
      final calm = FootballShot(-60, -120, 0, 0);
      final right = FootballShot(-60, -120, -10, 0);
      expect(right.x(right.crossingTime), lessThan(calm.x(calm.crossingTime)));
      final wet = FootballShot(-60, -120, 0, .12);
      expect(calm.goal, 0);
      expect(wet.goal, -1);
      expect(FootballShot(-120, -240, 0, .12).goal, 0);
    },
  );
  test('release speed adds power and waiting at the tip removes the boost', () {
    FootballShot straight(int ms, int hold) {
      final f = FootballFlick(Offset.zero, Duration.zero);
      f.sample(const Offset(0, -95), Duration(milliseconds: ms));
      f.sample(const Offset(0, -95), Duration(milliseconds: ms + hold));
      return f.shot(Duration(milliseconds: ms + hold), 0, 0)!;
    }

    final slow = straight(500, 0),
        quick = straight(65, 0),
        held = straight(65, 180);
    expect(quick.vz, greaterThan(slow.vz));
    expect(held.dy, slow.dy);
    expect(quick.bendSlope, 0);
    expect(quick.h(quick.crossingTime), greaterThan(slow.h(slow.crossingTime)));
  });
  test('opposite hooks through identical endpoints reach different goals', () {
    FootballShot hook(double side, int steps, double wind) {
      final f = FootballFlick(Offset.zero, Duration.zero);
      final points = [
        Offset.zero,
        Offset(28 * side, -90),
        const Offset(0, -180),
      ];
      for (var n = 0; n < 2; n++) {
        for (var i = 1; i <= steps; i++) {
          f.sample(
            Offset.lerp(points[n], points[n + 1], i / steps)!,
            Duration(microseconds: ((n + i / steps) * 200000).round()),
          );
        }
      }
      return f.shot(const Duration(milliseconds: 400), wind, .06)!;
    }

    final right = hook(-1, 1, 0), left = hook(1, 1, 0);
    expect(right.goal, 2);
    expect(left.goal, 1);
    expect(right.dx, hook(-1, 12, 0).dx);
    for (final w in [-10.0, 0.0, 10.0]) {
      final s = hook(-1, 6, w);
      final graded = FootballShot(s.dx, s.dy, w, s.wet);
      expect(s.x(s.crossingTime), closeTo(graded.x(graded.crossingTime), 1e-8));
      expect(s.goal, graded.goal);
      final half = s.crossingTime / 2;
      expect(s.x(half), lessThan(graded.x(half)));
    }
  });
  testWidgets('a finished round offers immediate replay at an eligible stop', (
    tester,
  ) async {
    final repo = FootballTransport()..question = 4;
    final catalog = QuizCatalog(repo);
    await catalog.load();
    final session = QuizSession(
      catalog,
      'horse',
      () => fixtures.fix,
      () => null,
    );
    await tester.pumpWidget(MaterialApp(home: QuizScreen(session: session)));
    await tester.pump();
    await session.kick(-106, -240);
    await tester.pump();
    expect(find.byKey(const ValueKey('attack-cooldown')), findsNothing);
    final replay = find.widgetWithText(FilledButton, 'Start next round');
    await tester.ensureVisible(replay);
    await tester.tap(replay);
    await tester.pump();
    expect(session.attempt!.questionNumber, 1);
    expect(session.attempt!.active, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    session.dispose();
    catalog.dispose();
  });
  testWidgets(
    'a winning kick shows its saved duck sticker on the capture receipt',
    (tester) async {
      final repo = FootballTransport()..winningKick = true;
      final catalog = QuizCatalog(repo);
      await catalog.load();
      final session = QuizSession(
        catalog,
        'horse',
        () => fixtures.fix,
        () => null,
      );
      await tester.pumpWidget(MaterialApp(home: QuizScreen(session: session)));
      await tester.pump();
      await session.kick(-106, -240);
      await tester.pump();
      expect(find.text('Hearts Duck sticker earned'), findsOneWidget);
      expect(find.text('Next question'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      session.dispose();
      catalog.dispose();
    },
  );
  testWidgets(
    'swipe football into an answer and receive server damage and advance immediately',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await (FontLoader(
        'Inter',
      )..addFont(rootBundle.load('assets/fonts/Inter-Variable.ttf'))).load();
      await (FontLoader('DMSerifDisplay')..addFont(
            rootBundle.load('assets/fonts/DMSerifDisplay-Regular.ttf'),
          ))
          .load();
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
      final repo = FootballTransport(), key = GlobalKey();
      final catalog = QuizCatalog(repo);
      await catalog.load();
      final session = QuizSession(
        catalog,
        'horse',
        () => fixtures.fix,
        () => null,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: 'Inter'),
          home: RepaintBoundary(
            key: key,
            child: QuizScreen(session: session),
          ),
        ),
      );
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 30));
      }
      expect(find.byType(FootballField), findsOneWidget);
      await tester.runAsync(
        () => precacheImage(
          const AssetImage('assets/games/stadium.webp'),
          tester.element(find.byType(FootballField)),
        ),
      );
      await tester.pump();

      await tester.pump();
      await fixtures.capture(tester, key, 'football-wind-390x844');
      final field = tester.getRect(
        find.byWidgetPredicate((w) => w is GameWidget),
      );
      final start = Offset(
        field.center.dx,
        field.top +
            field.height * (FootballShot.project(0, 0, 1).dy - 160) / 450,
      );
      final swipe = await tester.startGesture(start);
      await swipe.moveBy(
        Offset(-106 * field.width / 400, -240 * field.height / 450),
      );
      await tester.pump();
      await fixtures.capture(tester, key, 'football-aim-390x844');
      await swipe.up();
      for (var i = 0; i < 80; i++) {
        await tester.pump(const Duration(milliseconds: 25));
      }
      expect(repo.received, (-106, -240));
      expect(find.text('Correct'), findsOneWidget);
      expect(find.text('Your target: A'), findsOneWidget);
      expect(find.text('Your answer: Spacecraft'), findsOneWidget);
      expect(find.text('Damage: 50 HP'), findsOneWidget);
      await fixtures.capture(tester, key, 'football-receipt-390x844');
      expect(find.text('Question 1 of 4'), findsOneWidget);
      await tester.ensureVisible(find.text('Next question'));
      await tester.tap(find.text('Next question'));
      await tester.pump();
      expect(find.text('Question 2 of 4'), findsOneWidget);
      expect(find.byType(FootballField), findsOneWidget);
      repo.correct = false;
      await session.kick(-106, -240);
      await tester.pump();
      expect(find.text('Incorrect'), findsOneWidget);
      expect(find.text('Damage: 0 HP'), findsOneWidget);
      await fixtures.capture(tester, key, 'football-incorrect-390x844');
      await tester.pumpWidget(const SizedBox.shrink());
      session.dispose();
      catalog.dispose();
    },
  );
}
