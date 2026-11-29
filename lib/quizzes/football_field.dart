import 'package:flame/game.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../games/free_kick_game.dart';
import 'quiz_session.dart';

class FootballField extends StatefulWidget {
  const FootballField({
    super.key,
    required this.session,
    required this.enabled,
  });
  final QuizSession session;
  final bool enabled;
  @override
  State<FootballField> createState() => _FootballFieldState();
}

class _FootballFieldState extends State<FootballField>
    with WidgetsBindingObserver {
  late final FreeKickGame game;
  int? pointer;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final attempt = widget.session.attempt!;
    game = FreeKickGame(attempt.wind, attempt.wet, (dx, dy) async {
      await widget.session.kick(dx, dy);
      if (mounted && !widget.session.retryPending) game.resetShot();
    });
  }

  @override
  void didUpdateWidget(FootballField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) {
      pointer = null;
      game.cancel();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      pointer = null;
      game.cancel();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.session.attempt!;
    final wind = a.wind.abs() < .05
        ? 'Calm'
        : '${a.wind < 0 ? '←' : '→'} ${a.wind.abs().toStringAsFixed(1)} m/s';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, limits) {
            final columns =
                limits.maxWidth >= 290 &&
                    MediaQuery.textScalerOf(context).scale(14) < 22
                ? 2
                : 1;
            return Wrap(
              spacing: 8,
              runSpacing: 7,
              children: [
                for (final (i, choice) in a.choices.indexed)
                  SizedBox(
                    width: (limits.maxWidth - (columns - 1) * 8) / columns,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0xfffffdf6),
                        border: Border.all(color: const Color(0xffdedbcb)),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 7,
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 24,
                              height: 24,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: const Color(0xff233f39),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                String.fromCharCode(65 + i),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                choice,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xff233f39),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 10),
        DecoratedBox(
          decoration: const BoxDecoration(
            color: Color(0xff192f30),
            borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            child: Wrap(
              spacing: 14,
              runSpacing: 5,
              alignment: WrapAlignment.spaceBetween,
              children: [
                _condition(Icons.sports_football_outlined, 'Lv ${a.kickLevel}'),
                Semantics(
                  label: a.wind < 0
                      ? 'Wind from the right'
                      : a.wind > 0
                      ? 'Wind from the left'
                      : 'Calm wind',
                  child: _condition(Icons.air, wind),
                ),
                _condition(
                  a.wet < .005
                      ? Icons.wb_sunny_outlined
                      : Icons.water_drop_outlined,
                  a.wet < .005
                      ? 'Dry ball'
                      : 'Wet +${(a.wet * 100).round()}% mass',
                ),
              ],
            ),
          ),
        ),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: AspectRatio(
              aspectRatio: 400 / 450,
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(14),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Align(
                      alignment: Alignment.topCenter,
                      child: FractionallySizedBox(
                        widthFactor: 1,
                        heightFactor: 122 / 450,
                        child: Image.asset(
                          'assets/games/stadium.webp',
                          fit: BoxFit.cover,
                          alignment: Alignment.bottomCenter,
                        ),
                      ),
                    ),
                    RawGestureDetector(
                      gestures: {
                        EagerGestureRecognizer:
                            GestureRecognizerFactoryWithHandlers<
                              EagerGestureRecognizer
                            >(EagerGestureRecognizer.new, (_) {}),
                      },
                      child: Listener(
                        behavior: HitTestBehavior.opaque,
                        onPointerDown: (e) {
                          if (widget.enabled &&
                              pointer == null &&
                              game.start(e.localPosition, e.timeStamp)) {
                            pointer = e.pointer;
                          }
                        },
                        onPointerMove: (e) {
                          if (pointer == e.pointer) {
                            game.move(e.localPosition, e.timeStamp);
                          }
                        },
                        onPointerCancel: (e) {
                          if (pointer == e.pointer) {
                            pointer = null;
                            game.cancel();
                          }
                        },
                        onPointerUp: (e) {
                          if (pointer == e.pointer) {
                            pointer = null;
                            game.release(e.localPosition, e.timeStamp);
                          }
                        },
                        child: IgnorePointer(child: GameWidget(game: game)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text(
            'Swipe up to aim. Flick faster for power. Finish left or right to bend the kick.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: Color(0xff445750)),
          ),
        ),
      ],
    );
  }

  Widget _condition(IconData icon, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 16, color: const Color(0xffffcc82)),
      const SizedBox(width: 4),
      Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w600,
          fontSize: 13,
        ),
      ),
    ],
  );
}
