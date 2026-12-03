import 'package:flutter/material.dart';

class PixelBugButton extends StatelessWidget {
  const PixelBugButton({
    super.key,
    required this.enabled,
    required this.onPressed,
  });

  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    const mint = Color(0xffa5edce);
    const forest = Color(0xff07533d);
    return Semantics(
      toggled: enabled,
      child: FloatingActionButton.small(
        heroTag: 'campus-pixel-bug',
        tooltip: enabled ? 'Turn Pixel Bug off' : 'Turn Pixel Bug on',
        backgroundColor: enabled ? forest : mint,
        onPressed: onPressed,
        child: CustomPaint(
          size: const Size.square(24),
          painter: _PixelBugPainter(enabled ? mint : forest, enabled),
        ),
      ),
    );
  }
}

class _PixelBugPainter extends CustomPainter {
  const _PixelBugPainter(this.color, this.showMotion);
  final Color color;
  final bool showMotion;

  // Each filled cell is one square pixel of the beetle.
  static const sprite = [
    '..#...#..',
    '...#.#...',
    '...###...',
    '#.#####.#',
    '.###.###.',
    '..##.##..',
    '####.####',
    '..##.##..',
    '.###.###.',
    '#..###..#',
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()
      ..color = color
      ..isAntiAlias = false;
    canvas.scale(size.width / 12, size.height / 12);
    canvas.translate(showMotion ? 0.5 : 1.5, 1);
    for (var y = 0; y < sprite.length; y++) {
      for (var x = 0; x < sprite[y].length; x++) {
        if (sprite[y][x] == '#') {
          canvas.drawRect(Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1), ink);
        }
      }
    }
    if (showMotion) {
      canvas.drawRect(const Rect.fromLTWH(8, -1, 1, 2), ink);
      canvas.drawRect(const Rect.fromLTWH(10, 1, 1, 1), ink);
      canvas.drawRect(const Rect.fromLTWH(9, 2, 1, 1), ink);
      canvas.drawRect(const Rect.fromLTWH(10, 4, 2, 1), ink);
    }
  }

  @override
  bool shouldRepaint(_PixelBugPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.showMotion != showMotion;
}
