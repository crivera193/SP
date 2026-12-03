import 'package:campus_app/auth/registration_username_screen.dart';
import 'package:campus_app/trainer/trainer_profile.dart';
import 'team_fixtures.dart';
import 'dart:async';
import 'package:campus_app/teams/team_gate.dart';
import 'package:campus_app/teams/game_team.dart';
import 'package:campus_app/screens/main_screen.dart';
import 'package:campus_app/teams/team_selection_game.dart';
import 'package:campus_app/teams/team_selection_screen.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'team_membership_test.dart' show MemoryTeams;

void main() {
  setUpAll(() async {
    for (final entry in {
      'DMSerifDisplay': 'assets/fonts/DMSerifDisplay-Regular.ttf',
      'Inter': 'assets/fonts/Inter-Variable.ttf',
      'MaterialIcons': 'fonts/MaterialIcons-Regular.otf',
    }.entries) {
      await (FontLoader(
        entry.key,
      )..addFont(rootBundle.load(entry.value))).load();
    }
  });

  Future<void> open(
    WidgetTester tester,
    MemoryTeams repo, {
    Size size = const Size(390, 844),
    double scale = 1,
    String account = 'a',
    TrainerRepository? trainer,
    Widget child = const Scaffold(body: Text('MAIN APP')),
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(scale),
            disableAnimations: true,
          ),
          child: TeamGate(
            key: ValueKey(account),
            repository: repo,
            registrationTrainer: trainer,
            onSignOut: () async {},
            child: child,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    if (find.byType(GameWidget<TeamSelectionGame>).evaluate().isNotEmpty) {
      final game = tester
          .widget<GameWidget<TeamSelectionGame>>(
            find.byType(GameWidget<TeamSelectionGame>),
          )
          .game!;
      for (var frame = 0; frame < 100 && !game.isLoaded; frame++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      expect(game.isLoaded, isTrue);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }
  }

  testWidgets('Back to hats keeps the username and saves only the final hat', (
    tester,
  ) async {
    final trainer = _RegistrationTrainer();
    final teams = MemoryTeams();
    await open(tester, teams, trainer: trainer);
    expect(find.byType(RegistrationUsernameScreen), findsNothing);
    await tester.tap(find.byKey(const ValueKey('team-art_stuff')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Choose team'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<RegistrationUsernameScreen>(
            find.byType(RegistrationUsernameScreen),
          )
          .teamColor,
      artStuff.color,
    );
    expect(find.bySemanticsLabel('Forward-facing Vaquero'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Vaquero7');
    await tester.tap(find.text('Back to hats'));
    await tester.pump();
    expect(find.text('Choose your team'), findsOneWidget);
    expect(teams.writes, 0);
    expect(trainer.username, isNull);
    await tester.tap(find.byKey(const ValueKey('team-health_science')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Choose team'));
    await tester.pumpAndSettle();
    expect(find.text('Vaquero7'), findsOneWidget);
    expect(
      tester
          .widget<RegistrationUsernameScreen>(
            find.byType(RegistrationUsernameScreen),
          )
          .teamColor,
      healthScience.color,
    );
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(trainer.username, 'vaquero7');
    expect(teams.saved, healthScience);
    expect(teams.writes, 1);
    expect(find.text('MAIN APP'), findsOneWidget);
  });

  testWidgets('a returning player can revisit their permanent hat', (
    tester,
  ) async {
    final teams = MemoryTeams()..saved = artStuff;
    await open(tester, teams, trainer: _RegistrationTrainer());
    await tester.tap(find.text('Back to hats'));
    await tester.pump();
    expect(find.text('Your team'), findsOneWidget);
    expect(find.byKey(const ValueKey('team-health_science')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('team-art_stuff')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.byType(RegistrationUsernameScreen), findsOneWidget);
    expect(teams.writes, 0);
  });

  testWidgets('an interrupted team save resumes after the saved username', (
    tester,
  ) async {
    final trainer = _RegistrationTrainer();
    final teams = MemoryTeams()..saveFails = true;
    await open(tester, teams, trainer: trainer);
    Future<void> chooseHat() async {
      await tester.tap(find.byKey(const ValueKey('team-art_stuff')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Choose team'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    await chooseHat();
    await tester.enterText(find.byType(TextField), 'Vaquero7');
    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(trainer.username, 'vaquero7');
    expect(find.textContaining('Your choice was not saved'), findsOneWidget);
    expect(find.text('MAIN APP'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    teams.saveFails = false;
    await open(tester, teams, trainer: trainer);
    await chooseHat();
    expect(find.text('MAIN APP'), findsOneWidget);
    expect(teams.saved, artStuff);
  });

  testWidgets(
    'all hats show info; cancel and system back never save or bypass',
    (tester) async {
      final repo = MemoryTeams();
      await open(tester, repo);
      expect(find.text('MAIN APP'), findsNothing);
      for (final team in testTeams) {
        await tester.tap(find.byKey(ValueKey('team-${team.id}')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text(team.description), findsOneWidget);
        expect(find.text('${team.colorName} team'), findsOneWidget);
        expect(repo.writes, 0);
        await tester.tap(find.text('Choose another'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byType(TeamConfirmationDialog), findsNothing);
        expect(repo.writes, 0);
      }
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.text('Choose your team'), findsOneWidget);
      expect(find.text('MAIN APP'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'explicit confirmation disables duplicate save and enters app only after server success',
    (tester) async {
      final repo = MemoryTeams()..pending = Completer<GameTeam>();
      await open(tester, repo);
      await tester.tap(find.byKey(const ValueKey('team-art_stuff')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Choose team'));
      await tester.pump();
      expect(repo.writes, 1);
      expect(
        tester
            .widget<TextButton>(
              find.widgetWithText(TextButton, 'Choose another'),
            )
            .onPressed,
        isNull,
      );
      expect(find.text('MAIN APP'), findsNothing);
      repo.pending!.complete(artStuff);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('MAIN APP'), findsOneWidget);
      expect(find.byType(TeamConfirmationDialog), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('failed save stays in dialog and never unlocks app', (
    tester,
  ) async {
    await open(tester, MemoryTeams()..saveFails = true);
    await tester.tap(find.byKey(const ValueKey('team-health_science')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Choose team'));
    await tester.pump();
    expect(
      find.descendant(
        of: find.byType(TeamConfirmationDialog),
        matching: find.textContaining('Your choice was not saved'),
      ),
      findsOneWidget,
    );
    expect(find.text('MAIN APP'), findsNothing);
    expect(find.byType(TeamConfirmationDialog), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'assigned restored account skips; switching to teamless account discards routes and state',
    (tester) async {
      await open(tester, MemoryTeams()..saved = healthScience);
      expect(find.text('MAIN APP'), findsOneWidget);
      final context = tester.element(find.text('MAIN APP'));
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('PRIVATE GAME ROUTE')),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await open(tester, MemoryTeams(), account: 'b');
      expect(find.text('PRIVATE GAME ROUTE'), findsNothing);
      expect(find.text('MAIN APP'), findsNothing);
      expect(find.text('Choose your team'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('SP app bar has one trainer profile action', (tester) async {
    await open(
      tester,
      MemoryTeams()..saved = artStuff,
      child: const MainScreen(),
    );
    expect(find.byTooltip('Your player profile'), findsOneWidget);
    expect(find.byTooltip('Your permanent team'), findsNothing);
    expect(find.text('Sign out'), findsOneWidget);
    expect(find.text('Edinburg Campus'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'failed membership check exposes retry instead of choices or main app',
    (tester) async {
      final repo = MemoryTeams()..loadFails = true;
      await open(tester, repo);
      expect(find.text('Retry team check'), findsOneWidget);
      expect(find.text('MAIN APP'), findsNothing);
      expect(find.byType(TeamSelectionScreen), findsNothing);
      repo.loadFails = false;
      await tester.tap(find.text('Retry team check'));
      await tester.pump();
      expect(find.byType(TeamSelectionScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'scene pauses under dialog and stays paused through background/resume',
    (tester) async {
      await open(tester, MemoryTeams());
      final game = tester
          .widget<GameWidget<TeamSelectionGame>>(
            find.byType(GameWidget<TeamSelectionGame>),
          )
          .game!;
      expect(game.reducedMotion, isTrue);
      await tester.tap(find.byKey(const ValueKey('team-health_science')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(game.paused, isTrue);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(game.paused, isTrue);
      await tester.tap(find.text('Choose another'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(game.paused, isFalse);
    },
  );

  testWidgets('three teams fit narrow phones without horizontal scrolling', (
    tester,
  ) async {
    for (final size in [const Size(320, 640), const Size(384, 832)]) {
      await open(tester, MemoryTeams(), size: size, account: size.toString());
      expect(find.text('Swipe to see all teams.'), findsNothing);
      final first = find.byKey(const ValueKey('team-health_science'));
      final last = find.byKey(const ValueKey('team-art_stuff'));
      final original = tester.getTopLeft(first);
      expect(tester.getRect(first).left, greaterThanOrEqualTo(0));
      expect(tester.getRect(last).right, lessThanOrEqualTo(size.width));
      await tester.drag(first, const Offset(-160, 0));
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.getTopLeft(first), original);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('real scene and confirmation review captures', (tester) async {
    await open(tester, MemoryTeams());
    if (const bool.fromEnvironment('CAPTURE_TEAM_REVIEW')) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('../output/team-review/scene-390x844.png'),
      );
    }
    await tester.tap(find.byKey(const ValueKey('team-math_engineering')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    if (const bool.fromEnvironment('CAPTURE_TEAM_REVIEW')) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('../output/team-review/confirmation-390x844.png'),
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'server-added fourth team has its own hat, label and confirmation',
    (tester) async {
      final added = GameTeam.fromJson({
        'id': 'new_team',
        'display_name': 'New Team',
        'color_name': 'Green',
        'color_hex': '#22aa44',
        'description': 'New server content',
      });
      final repo = MemoryTeams()..choices = [...testTeams, added];
      await open(tester, repo);
      final game = tester
          .widget<GameWidget<TeamSelectionGame>>(
            find.byType(GameWidget<TeamSelectionGame>),
          )
          .game!;
      expect(game.teams.length, 4);
      await tester.ensureVisible(find.byKey(const ValueKey('team-new_team')));
      await tester.pump();
      if (const bool.fromEnvironment('CAPTURE_TEAM_REVIEW')) {
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('../output/team-review/four-teams-390x844.png'),
        );
      }
      await tester.tap(find.byKey(const ValueKey('team-new_team')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Green team'), findsOneWidget);
      expect(repo.writes, 0);
      await tester.tap(find.text('Choose team'));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(repo.saved, added);
      expect(find.text('MAIN APP'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'small phone, landscape and large text retain reachable semantic choices',
    (tester) async {
      final semantics = tester.ensureSemantics();
      for (final size in [const Size(320, 640), const Size(844, 390)]) {
        await open(
          tester,
          MemoryTeams(),
          size: size,
          scale: 1.6,
          account: size.toString(),
        );
        for (final team in testTeams) {
          final button = find.widgetWithText(TextButton, team.displayName);
          await tester.ensureVisible(button);
          await tester.tap(button);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          await tester.ensureVisible(find.text('Choose another'));
          await tester.tap(find.text('Choose another'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
        }
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      semantics.dispose();
    },
  );
}

class _RegistrationTrainer extends Fake implements TrainerRepository {
  String? username;
  @override
  Future<TrainerSnapshot> load() async => TrainerSnapshot(
    {'username': username, 'display_name': '', 'bio': '', 'revision': 0},
    {'xp': 0},
    [
      {'level': 1, 'min_xp': 0},
    ],
    [
      {'min_level': 1},
    ],
    [],
    {},
    [
      {'id': 'cowboy'},
    ],
  );
  @override
  Future<void> save({
    required String username,
    required String name,
    required String bio,
    required String major,
    required String? avatar,
    required int revision,
  }) async {
    this.username = username;
  }
}
