import 'package:campus_app/trainer/trainer_card_screen.dart';
import 'package:campus_app/trainer/stop_badges.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'location_quiz_test.dart' as fixture;

void main() {
  testWidgets(
    'another player can see a public trainer card and replay landmark badges',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await (FontLoader(
        'Inter',
      )..addFont(rootBundle.load('assets/fonts/Inter-Variable.ttf'))).load();
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
      final key = GlobalKey();
      final landmarks = {
        'cats': 'Kitty Island',
        'plant': 'Monstera Plant',
        'horse': 'Bronco Point',
        'duck': 'Computer Science (EIEAB)',
        'butterfly': 'Floral Butterfly',
      };
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            fontFamily: 'Inter',
            colorSchemeSeed: const Color(0xff123d2b),
          ),
          home: RepaintBoundary(
            key: key,
            child: TrainerCardScreen(
              profileNumber: 7,
              loadCard: (number) async {
                expect(number, 7);
                return {
                  'username': 'alex',
                  'major': 'Reading',
                  'level': 4,
                  'team': fixture.team('Math and Engineering', '#ff9292'),
                  'duck_stickers': [
                    for (final style in [
                      'christmas',
                      'hearts',
                      'angry',
                      'happy',
                      'shiny',
                    ])
                      {
                        'id': style,
                        'name': '$style duck',
                        'animation': 'duck-$style',
                        'quantity': style == 'happy' ? 2 : 1,
                      },
                  ],
                  'badges': [
                    for (final item in landmarks.entries)
                      {
                        'id': item.key,
                        'name': item.value,
                        'animation': item.key,
                      },
                  ],
                };
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final id in [
        ...landmarks.keys,
        for (final s in ['christmas', 'hearts', 'angry', 'happy', 'shiny'])
          for (final family in [
            'duck',
            'dragon',
            'horse',
            'plant',
            'butterfly',
            'cats',
          ])
            '$family-$s',
      ]) {
        await tester.runAsync(
          () => AssetLottie('assets/animations/badges/$id.json').load(),
        );
      }
      await tester.runAsync(
        () => precacheImage(
          const AssetImage('assets/teams/cowboy-hat.png'),
          tester.element(find.byType(TeamHat)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('@alex'), findsOneWidget);
      expect(find.text('Major: Reading'), findsOneWidget);
      expect(find.text('Trainer level 4'), findsOneWidget);
      expect(find.byType(BadgeMedal), findsNWidgets(10));
      expect(find.text('Capture stickers'), findsOneWidget);
      expect(find.text('happy duck ×2'), findsOneWidget);
      expect(find.text('Edit profile'), findsNothing);
      await fixture.capture(tester, key, 'location-badge-public-profile');
      await tester.tap(find.byType(BadgeMedal).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);
    },
  );
}
