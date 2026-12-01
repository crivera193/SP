import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:campus_app/quizzes/quiz_markers.dart';

void main() {
  testWidgets('shattered glass stays visible and takes each new owner color', (
    tester,
  ) async {
    const asset = 'assets/animations/markers/shattering-stained-glax.json';
    await tester.runAsync(() => AssetLottie(asset).load());
    final key = GlobalKey();
    for (final color in <Color?>[
      null,
      const Color(0xffff9292),
      const Color(0xff77bfff),
      const Color(0xffffdf7b),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Center(
              child: RepaintBoundary(
                key: key,
                child: SizedBox.square(
                  dimension: 96,
                  child: TeamLottie(asset: asset, color: color),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byIcon(Icons.error_outline), findsNothing);
      final counts = await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage();
        final data = (await image.toByteData(
          format: ui.ImageByteFormat.rawStraightRgba,
        ))!;
        image.dispose();
        var visible = 0, matching = 0;
        for (var i = 0; i < data.lengthInBytes; i += 4) {
          if (data.getUint8(i + 3) < 160) continue;
          visible++;
          final pixel = HSLColor.fromColor(
            Color.fromARGB(
              255,
              data.getUint8(i),
              data.getUint8(i + 1),
              data.getUint8(i + 2),
            ),
          );
          if (color != null &&
              pixel.saturation > .2 &&
              ((pixel.hue - HSLColor.fromColor(color).hue + 540) % 360 - 180)
                      .abs() <
                  12)
            matching++;
        }
        return (visible, matching);
      });
      expect(counts!.$1, greaterThan(120));
      if (color != null)
        expect(counts.$2, greaterThan(80), reason: 'Owner $color');
    }
  });
}
