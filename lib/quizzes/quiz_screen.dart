import 'football_field.dart';
import '../trainer/stop_badges.dart';
import '../trainer/trainer_card_screen.dart';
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
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      _changed();
      unawaited(widget.session.refreshExpired());
    });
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
          key: ValueKey(a?.id),
          padding: EdgeInsets.all(a?.football == true ? 16 : 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (s.busy) const LinearProgressIndicator(),
              if (point == null)
                const Text('This location has been disabled or removed.'),
              if (point?.hp != null && point?.maxHp != null) _Health(point!),
              if (point?.friendly == true)
                const Text('Your team controls this stop.'),
              if (a != null) ...[
                if (a.hasRound)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Question ${a.questionNumber} of ${a.roundSize}',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                  ),
                if (s.shotSeconds case final int seconds)
                  Text('$seconds seconds left'),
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
                  if (a.football)
                    _KickReceipt(a)
                  else
                    Text(
                      a.correct == true
                          ? 'Correct! ${a.awardedPoints} ${a.awardedPoints == 1 ? 'point' : 'points'} saved for your team.'
                          : 'Incorrect. No points awarded.',
                      key: const ValueKey('quiz-result'),
                    ),
                  const SizedBox(height: 12),
                  if ((!a.hasRound || a.finished) && s.cooldownSeconds > 0)
                    Row(
                      children: [
                        const Icon(Icons.timer_outlined, size: 18),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Next quiz in ${s.cooldownSeconds ~/ 60}:${(s.cooldownSeconds % 60).toString().padLeft(2, '0')}',
                            key: const ValueKey('attack-cooldown'),
                          ),
                        ),
                      ],
                    )
                  else if (a.hasRound && point?.friendly != true)
                    FilledButton.icon(
                      onPressed: s.busy || reason != null
                          ? null
                          : () => unawaited(s.nextQuestion()),
                      icon: const Icon(Icons.arrow_forward),
                      label: Text(
                        a.finished ? 'Start next round' : 'Next question',
                      ),
                    )
                  else if (!a.hasRound)
                    const Text(
                      'You can open this location again for another quiz.',
                    ),
                ] else if (a.active) ...[
                  if (a.football)
                    FootballField(
                      key: ValueKey(a.id),
                      session: s,
                      enabled:
                          !s.busy &&
                          !s.retryPending &&
                          point?.friendly != true &&
                          s.shotSeconds != 0 &&
                          reason == null,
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
              if (reason != null &&
                  (a?.answered != true || a?.hasRound == true))
                Text(reason),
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

String _hp(double value) =>
    value.toStringAsFixed(4).replaceFirst(RegExp(r'\.?0+$'), '');

class _Health extends StatelessWidget {
  const _Health(this.point);
  final QuizLocation point;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Stop health  ${_hp(point.hp!)} / ${_hp(point.maxHp!)} HP',
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: 4),
        LinearProgressIndicator(
          value: point.hp! / point.maxHp!,
          minHeight: 6,
          color: const Color(0xff25756a),
        ),
      ],
    ),
  );
}

class _KickReceipt extends StatelessWidget {
  const _KickReceipt(this.attempt);
  final QuizAttempt attempt;
  @override
  Widget build(BuildContext context) {
    final a = attempt;
    final hit = a.hitGoal ?? -1;
    final title = a.timedOut
        ? 'Time expired'
        : hit < 0
        ? 'Kick missed'
        : a.correct == true
        ? 'Correct'
        : 'Incorrect';
    return Card(
      color: const Color(0xff193431),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: DefaultTextStyle(
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 16,
            height: 1.35,
            color: Colors.white,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                key: const ValueKey('quiz-result'),
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Divider(color: Color(0xff79938c)),
              Text(
                hit < 0
                    ? 'Your target: None'
                    : 'Your target: ${String.fromCharCode(65 + hit)}',
              ),
              Text(
                hit < 0
                    ? 'Your answer: No selection'
                    : 'Your answer: ${a.choices[hit]}',
              ),
              if (a.damage != null) Text('Damage: ${_hp(a.damage!)} HP'),
              Text(
                '+${a.xpGain} XP',
                style: const TextStyle(
                  color: Color(0xffffcf83),
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (a.duckSticker case final sticker?)
                Row(
                  children: [
                    BadgeMedal(sticker, key: ValueKey(a.id), celebrate: true),
                    const SizedBox(width: 12),
                    Expanded(child: Text('${sticker.name} sticker earned')),
                  ],
                ),
              if (a.badgeEarned)
                Row(
                  children: [
                    BadgeMedal(
                      StopBadge(
                        a.location.id,
                        a.location.name,
                        a.location.animation,
                      ),
                      celebrate: true,
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Text('${a.location.name} badge earned')),
                  ],
                ),
              if (a.captured)
                Text(
                  'Stop captured by ${a.location.owner?.displayName ?? 'your team'}',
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
                  : location.hp != null
                  ? 'Controlled by ${location.owner!.displayName}'
                  : 'Leader: ${location.owner!.displayName}',
              key: const ValueKey('quiz-owner'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            if (location.capturerNumber case final number?)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.account_circle_outlined),
                  label: Text('Captured by @${location.capturerHandle}'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => TrainerCardScreen(profileNumber: number),
                    ),
                  ),
                ),
              ),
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
