import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/widgets.dart';

/// Owns a single music player across routes, for the foreground app only.
class BackgroundMusic extends StatefulWidget {
  const BackgroundMusic({super.key, required this.child});

  final Widget child;

  @override
  State<BackgroundMusic> createState() => _BackgroundMusicState();
}

class _BackgroundMusicState extends State<BackgroundMusic> {
  final _player = AudioPlayer(playerId: 'campus-background-music');
  late final AppLifecycleListener _lifecycle;
  Future<void> _pending = Future.value();
  bool _foreground = false;
  bool _prepared = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onStateChange: _onStateChange);
    _onStateChange(WidgetsBinding.instance.lifecycleState);
  }

  void _onStateChange(AppLifecycleState? state) {
    final foreground = state == AppLifecycleState.resumed;
    if (_foreground == foreground) return;
    _foreground = foreground;
    _pending = _pending
        .then((_) => _syncPlayback())
        .catchError(
          (Object error) =>
              debugPrint('Background music playback failed: $error'),
        );
  }

  Future<void> _syncPlayback() async {
    if (!mounted) return;
    if (!_foreground) {
      if (_prepared) await _player.pause();
      return;
    }
    if (!_prepared) {
      await _player.setAudioContext(
        AudioContext(
          android: const AudioContextAndroid(
            usageType: AndroidUsageType.game,
            audioFocus: AndroidAudioFocus.none,
          ),
          iOS: AudioContextIOS(category: AVAudioSessionCategory.ambient),
        ),
      );
      await _player.setReleaseMode(ReleaseMode.loop);
      await _player.setVolume(0.35);
      await _player.setSource(AssetSource('audio/goldenrod_lower.mp3'));
      _prepared = true;
    }
    if (mounted && _foreground && _player.state != PlayerState.playing) {
      await _player.resume();
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _foreground = false;
    _pending
        .then((_) => _player.dispose())
        .catchError(
          (Object error) =>
              debugPrint('Background music disposal failed: $error'),
        );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
