import 'football_field.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'quiz_models.dart';
import 'quiz_repository.dart';
import 'quiz_session.dart';

class QuizScreen extends StatefulWidget {
  const QuizScreen({super.key, required this.session, this.openTimer});
  final QuizSession session;
  final Stopwatch? openTimer;
  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  Timer? _timer;
  bool _reportedQuestionFrame = false;
  @override
  void initState() {
    super.initState();
    widget.session.addListener(_changed);
    widget.session.catalog.addListener(_changed);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _changed());
    unawaited(widget.session.load());
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _timer?.cancel();
    widget.session.removeListener(_changed);
    widget.session.catalog.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session, point = s.location, a = s.attempt;
    if (a != null &&
        a.active &&
        a.prompt.isNotEmpty &&
        !_reportedQuestionFrame &&
        widget.openTimer != null) {
      _reportedQuestionFrame = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        debugPrint(
          'SP_QUIZ_FRAME ${a.id} ${widget.openTimer!.elapsedMicroseconds}',
        );
      });
    }
    final reason = s.unavailableReason();
    return Scaffold(
      backgroundColor: a?.football == true ? const Color(0xfff8f6ed) : null,
      appBar: AppBar(
        backgroundColor: a?.football == true ? const Color(0xff193431) : null,
        foregroundColor: a?.football == true ? Colors.white : null,
        title: Text(point?.name ?? 'Location quiz'),
        actions: [
          if (a?.football == true)
            const Padding(
              padding: EdgeInsets.only(right: 16),
              child: Icon(
                Icons.sports_football_outlined,
                color: Color(0xffffcf83),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(a?.football == true ? 16 : 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (s.busy) const LinearProgressIndicator(),
              if (point == null)
                const Text('This location has been disabled or removed.'),
              if (a != null) ...[
                Text(
                  a.prompt,
                  key: const ValueKey('quiz-question'),
                  style: a.football
                      ? const TextStyle(
                          fontFamily: 'DMSerifDisplay',
                          fontSize: 25,
                          height: 1.14,
                          color: Color(0xff193431),
                        )
                      : Theme.of(context).textTheme.headlineSmall,
                ),
                SizedBox(height: a.football ? 12 : 20),
                if (a.answered) ...[
                  Text(
                    a.correct == true
                        ? 'Correct! ${a.awardedPoints} ${a.awardedPoints == 1 ? 'point' : 'points'} saved for your team.'
                        : a.hitGoal == -1
                        ? 'Kick missed. No points awarded.'
                        : 'Incorrect. No points awarded.',
                    key: const ValueKey('quiz-result'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  if (a.football)
                    Card(
                      color: const Color(0xff193431),
                      child: ListTile(
                        leading: Icon(
                          a.captured ? Icons.flag : Icons.sports_football,
                          color: const Color(0xffffcf83),
                        ),
                        title: Text(
                          '${a.captured ? "Location captured! " : ""}+${a.xpGain} XP',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        subtitle: Text(
                          a.hitGoal == null || a.hitGoal! < 0
                              ? 'Wide of the targets'
                              : 'Goal ${String.fromCharCode(65 + a.hitGoal!)} · ${a.choices[a.hitGoal!]}',
                          style: const TextStyle(color: Color(0xffe2e9df)),
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  Text(
                    s.cooldownSeconds > 0
                        ? 'Next quiz in ${s.cooldownSeconds ~/ 60}:${(s.cooldownSeconds % 60).toString().padLeft(2, '0')}'
                        : 'You can open this location again for another quiz.',
                  ),
                ] else if (a.active) ...[
                  if (a.football)
                    FootballField(
                      key: ValueKey(a.id),
                      session: s,
                      enabled: !s.busy && !s.retryPending && reason == null,
                    )
                  else
                    for (final choice in [true, false])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: FilledButton(
                          onPressed: s.busy || s.retryPending || reason != null
                              ? null
                              : () => unawaited(s.answer(choice)),
                          key: ValueKey(choice ? 'quiz-true' : 'quiz-false'),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Text(choice ? 'A. True' : 'B. False'),
                          ),
                        ),
                      ),
                ] else
                  const Text(
                    'This quiz changed. Return to the map and reopen it.',
                  ),
              ],
              if (reason != null && a?.answered != true) Text(reason),
              if (s.error case final String error) ...[
                const SizedBox(height: 16),
                if (error != reason)
                  Text(error, key: const ValueKey('quiz-error')),
                OutlinedButton(
                  onPressed: s.busy ? null : () => unawaited(s.load()),
                  child: Text(
                    s.retryPending ? 'Retry saved answer' : 'Retry quiz',
                  ),
                ),
              ],
              if (point != null) ...[
                const SizedBox(height: 24),
                QuizScoreboard(location: point),
              ],
              const SizedBox(height: 24),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Return to map'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class QuizScoreboard extends StatelessWidget {
  const QuizScoreboard({super.key, required this.location});
  final QuizLocation location;
  @override
  Widget build(BuildContext context) {
    final highest = location.scores.fold<int>(
      0,
      (value, score) => score.points > value ? score.points : value,
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              location.owner == null
                  ? 'Unclaimed location'
                  : 'Leader: ${location.owner!.displayName}',
              key: const ValueKey('quiz-owner'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            for (final score in location.scores)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Semantics(
                  label: '${score.team.displayName}, ${score.points} points',
                  child: ExcludeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(child: Text(score.team.displayName)),
                            const SizedBox(width: 12),
                            Text('${score.points} points'),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            key: ValueKey('quiz-score-${score.team.id}'),
                            value: highest == 0 ? 0 : score.points / highest,
                            minHeight: 12,
                            color: score.team.color,
                            backgroundColor: score.team.color.withValues(
                              alpha: .18,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class QuizCatalogNotice extends StatelessWidget {
  const QuizCatalogNotice({super.key, required this.catalog});
  final QuizCatalog catalog;
  @override
  Widget build(BuildContext context) => Material(
    borderRadius: BorderRadius.circular(12),
    color: Theme.of(context).colorScheme.surface,
    child: Padding(
      padding: const EdgeInsets.all(8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              catalog.error ??
                  (catalog.loaded
                      ? 'No quiz locations are available.'
                      : 'Loading quiz locations…'),
            ),
          ),
          if (catalog.error != null)
            TextButton(
              onPressed: () => unawaited(catalog.load()),
              child: const Text('Retry'),
            ),
        ],
      ),
    ),
  );
}
