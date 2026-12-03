import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:lottie/lottie.dart';

import 'quiz_models.dart';

/// Displays the animation for each quiz location and enables taps for eligible players.
class QuizMarkers extends StatelessWidget {
  const QuizMarkers({
    super.key,
    required this.locations,
    required this.positions,
    this.showCornerAnimation = false,
    required this.canOpen,
    required this.onOpen,
  });

  final List<QuizLocation> locations;
  final Map<String, Offset> positions;
  final bool showCornerAnimation;
  final bool Function(QuizLocation) canOpen;
  final void Function(QuizLocation) onOpen;

  @override
  Widget build(BuildContext context) {
    // Mapbox returns (-1, -1) for unprojectable landmarks. Its Android
    // adapter converts native pixels to logical pixels before returning them.
    final missing = defaultTargetPlatform == TargetPlatform.android
        ? -1 / MediaQuery.devicePixelRatioOf(context)
        : -1.0;
    final missingPosition = Offset(missing, missing);
    return LayoutBuilder(
      builder: (context, bounds) => Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          for (final location in locations)
            for (var i = 0; i < location.artOffsets.length; i++)
              if (positions['${location.id}#$i'] case final Offset position)
                if (position != missingPosition)
                  _marker(location, position, i, bounds)
                else if (showCornerAnimation)
                  _marker(location, position, i, bounds, decorative: true),
        ],
      ),
    );
  }

  Widget _marker(
    QuizLocation location,
    Offset position,
    int index,
    BoxConstraints bounds, {
    bool decorative = false,
  }) {
    final enabled = canOpen(location);
    final (width, height, anchorY) = switch (location.animation) {
      'horse' => (120.0, 120.0, 75.0),
      'plant' || 'butterfly' => (90.0, 110.0, 110.0),
      'stained-glass' => (96.0, 96.0, 48.0),
      'duck' => (210.0, 140.0, 116.2),
      _ => (90.0, 65.0, 59.0),
    };

    if (position.dx < -width ||
        position.dy < -height ||
        position.dx > bounds.maxWidth + width ||
        position.dy > bounds.maxHeight + height) {
      return const SizedBox.shrink();
    }

    final asset = switch (location.animation) {
      'horse' => 'assets/animations/animals/stallion.json',
      'plant' => 'assets/animations/plants/Monstera_leaf.json',
      'stained-glass' =>
        'assets/animations/markers/shattering-stained-glax.json',
      'duck' => 'assets/animations/animals/walking-duck.json',
      'butterfly' => 'assets/animations/plants/floral-butterfly.json',
      _ =>
        'assets/animations/kitty-island/cat-${const ['dark', 'orange', 'gray'][index % 3]}.json',
    };

    final artwork = RepaintBoundary(
      child: TeamLottie(
        key: ValueKey(asset),
        asset: asset,
        color: location.owner?.color,
      ),
    );
    return Positioned(
      key: ValueKey('${location.id}:$index'),
      left: position.dx - width / 2 + (location.animation == 'horse' ? 10 : 0),
      top: position.dy - anchorY,
      width: width,
      height: height,
      child: decorative
          ? ExcludeSemantics(child: IgnorePointer(child: artwork))
          : Semantics(
              label:
                  '${location.name}, ${location.owner?.displayName ?? 'unclaimed'}, '
                  '${enabled ? 'Open quiz' : 'quiz unavailable'}',
              button: true,
              enabled: enabled,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: enabled ? () => onOpen(location) : null,
                child: artwork,
              ),
            ),
    );
  }
}

/// Applies team colors while preserving the animation's shading and details.
class TeamLottie extends StatefulWidget {
  const TeamLottie({super.key, required this.asset, this.color});

  final String asset;
  final Color? color;

  @override
  State<TeamLottie> createState() => _TeamLottieState();
}

class _TeamLottieState extends State<TeamLottie>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this);
  bool _loaded = false;

  void _sync() {
    if (!_loaded) return;

    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
      _controller.value = 0;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  Color _tint(Color? start, Color? end, double progress) {
    final source = Color.lerp(start, end, progress) ?? widget.color!;
    final original = HSLColor.fromColor(source);
    final target = HSLColor.fromColor(widget.color!);

    if (original.lightness < .04 || original.lightness > .96) return source;

    return target
        .withLightness(
          (original.lightness * .65 + target.lightness * .35).clamp(.08, .94),
        )
        .toColor()
        .withValues(alpha: source.a);
  }

  @override
  Widget build(BuildContext context) => Lottie.asset(
    widget.asset,
    controller: _controller,
    fit: BoxFit.contain,
    delegates: widget.color == null
        ? null
        : LottieDelegates(
            values: [
              ValueDelegate.color(
                const ['**'],
                callback: (frame) => _tint(
                  frame.startValue,
                  frame.endValue,
                  frame.interpolatedKeyframeProgress,
                ),
              ),
              ValueDelegate.strokeColor(
                const ['**'],
                callback: (frame) => _tint(
                  frame.startValue,
                  frame.endValue,
                  frame.interpolatedKeyframeProgress,
                ),
              ),
            ],
          ),
    onLoaded: (composition) {
      _controller.duration = composition.duration;
      _loaded = true;
      _sync();
    },
    errorBuilder: (context, error, stack) => const Center(
      child: Icon(
        Icons.error_outline,
        semanticLabel: 'Marker animation unavailable',
      ),
    ),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
