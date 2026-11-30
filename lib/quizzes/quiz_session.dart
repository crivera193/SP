import 'package:flutter/foundation.dart';
import '../map/campus_fix.dart';
import 'quiz_models.dart';
import 'quiz_repository.dart';

/// No optimistic credit. Retain one command/choice across an uncertain response.
class QuizSession extends ChangeNotifier {
  QuizSession(
    this.catalog,
    this.locationId,
    this.currentFix,
    this.unavailableReason,
  );
  final QuizCatalog catalog;
  final String locationId;
  final CampusFix? Function() currentFix;
  final String? Function() unavailableReason;
  String _request = quizRequestId();
  String? _previousQuestion;
  final _clock = Stopwatch();
  QuizAttempt? attempt;
  bool busy = false, _disposed = false;
  String? error, _command;
  bool? _selected;
  (int, int)? _swipe;
  CampusFix? _pendingFix;
  bool get retryPending => _command != null;
  QuizLocation? get location => catalog.find(locationId);
  int get cooldownSeconds {
    final a = attempt;
    if (a == null || a.retryAt == null) return 0;
    return ((a.retryAt!.difference(a.serverNow).inMilliseconds -
                _clock.elapsedMilliseconds) /
            1000)
        .ceil()
        .clamp(0, 86400);
  }

  int? get shotSeconds {
    final a = attempt;
    if (a == null || a.deadline == null || !a.active) return null;
    return ((a.deadline!.difference(a.serverNow).inMilliseconds -
                _clock.elapsedMilliseconds) /
            1000)
        .ceil()
        .clamp(0, 3600);
  }

  int _nextReadMs = 0;
  Future<void> refreshExpired() async {
    if (_disposed ||
        busy ||
        retryPending ||
        shotSeconds != 0 ||
        _clock.elapsedMilliseconds < _nextReadMs)
      return;
    busy = true;
    try {
      _accept(
        await (catalog.repository as KickRepository).readAttempt(attempt!.id),
      );
    } catch (_) {
      _nextReadMs = _clock.elapsedMilliseconds + 3000;
      error = 'Checking the result with the server.';
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  void _accept(QuizAttempt next) {
    if (_disposed) return;
    attempt = next;
    _nextReadMs = 0;
    _clock
      ..reset()
      ..start();
    catalog.apply(next.location);
    error = null;
  }

  Future<void> nextQuestion() async {
    final answered = attempt;
    if (_disposed ||
        busy ||
        retryPending ||
        answered == null ||
        !answered.answered ||
        !answered.hasRound ||
        location?.friendly == true ||
        (answered.finished && cooldownSeconds > 0)) {
      return;
    }
    if (_previousQuestion != answered.id) {
      _request = quizRequestId();
      _previousQuestion = answered.id;
    }
    await load();
  }

  Future<void> load() async {
    if (busy || _disposed) return;
    if (location?.friendly == true && !retryPending) return;
    if (retryPending) {
      await retry();
      return;
    }
    final reason = unavailableReason(), fix = currentFix();
    if (reason != null || fix == null) {
      error = reason ?? 'A fresh GPS position is required.';
      notifyListeners();
      return;
    }
    busy = true;
    notifyListeners();
    try {
      final repository = catalog.repository;
      final previous = _previousQuestion;
      var next = previous == null
          ? await repository.begin(locationId, _request, fix)
          : await (repository as KickRepository).nextQuestion(
              locationId,
              _request,
              previous,
              fix,
            );
      if (next.generating && repository is SupabaseQuizRepository) {
        next = await repository.waitUntilReady(next.id);
      }
      if (next.status == 'generation_failed') {
        error = 'Could not generate the quiz. Try again.';
        return;
      }
      _accept(next);
    } catch (_) {
      if (!_disposed) {
        error = 'Could not load the quiz. Check your connection and retry.';
      }
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> answer(bool selected) => _submit(selected, null);
  Future<void> kick(int dx, int dy) => _submit(null, (dx, dy));
  Future<void> _submit(bool? selected, (int, int)? swipe) async {
    if (busy ||
        _disposed ||
        attempt?.active != true ||
        location?.friendly == true ||
        shotSeconds == 0 ||
        retryPending)
      return;
    final reason = unavailableReason(), fix = currentFix();
    if (reason != null || fix == null) {
      error = reason ?? 'A fresh GPS position is required.';
      notifyListeners();
      return;
    }
    _command = quizRequestId();
    _selected = selected;
    _swipe = swipe;
    _pendingFix = fix;
    await retry();
  }

  Future<void> retry() async {
    if (busy || _disposed || _command == null || attempt == null) return;
    busy = true;
    notifyListeners();
    try {
      final swipe = _swipe;
      final next = swipe != null
          ? await (catalog.repository as KickRepository).kick(
              attempt!.id,
              _command!,
              swipe.$1,
              swipe.$2,
              currentFix() ?? _pendingFix!,
            )
          : await catalog.repository.answer(
              attempt!.id,
              _command!,
              _selected!,
              currentFix() ?? _pendingFix!,
            );
      if (_disposed) return;
      _accept(next);
      _command = null;
      _selected = null;
      _swipe = null;
      _pendingFix = null;
    } catch (_) {
      if (!_disposed) {
        error =
            'The answer is not confirmed. Retry the same answer to check its saved result.';
      }
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _clock.stop();
    super.dispose();
  }
}
