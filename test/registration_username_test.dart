import 'package:campus_app/auth/registration_username_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'registration validates, retries a taken name, and returns the normalized username',
    (tester) async {
      String? result;
      final checked = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                child: const Text('Register'),
                onPressed: () async {
                  result = await Navigator.of(context).push<String>(
                    MaterialPageRoute(
                      builder: (_) => RegistrationUsernameScreen(
                        teamColor: Colors.amber,
                        onBackToHats: (_) => Navigator.of(context).pop(),
                        saveUsername: (name) async {
                          checked.add(name);
                          if (name == 'cowboy_7') {
                            Navigator.of(context).pop(name);
                          }
                          return name == 'cowboy_7';
                        },
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Register'));
      await tester.pumpAndSettle();
      expect(find.text('What do they call you, cowboy?'), findsOneWidget);
      Future<void> submit(String text) async {
        await tester.enterText(find.byType(TextField), text);
        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();
      }

      await submit('2x');
      expect(checked, isEmpty);
      await submit('Taken');
      expect(find.text('That username is already taken.'), findsOneWidget);
      await submit('Cowboy_7');
      expect(result, 'cowboy_7');
      expect(checked, ['taken', 'cowboy_7']);
    },
  );
}
