import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import '../teams/game_team.dart';

class StopBadge {
  const StopBadge(this.id, this.name, this.animation, {this.quantity = 1});
  factory StopBadge.fromJson(Map<String, dynamic> json) => StopBadge(
    json['id'] as String,
    json['name'] as String,
    json['animation'] as String,
    quantity: json['quantity'] as int? ?? 1,
  );
  final String id, name, animation;
  final int quantity;
  static List<StopBadge> list(dynamic rows) => [
    for (final row in rows as List? ?? const [])
      StopBadge.fromJson(Map<String, dynamic>.from(row as Map)),
  ];
}

class TeamHat extends StatelessWidget {
  const TeamHat(this.team, {super.key});
  final GameTeam team;
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Image.asset(
        'assets/teams/cowboy-hat.png',
        width: 96,
        height: 65,
        fit: BoxFit.cover,
        color: team.color.withValues(alpha: .7),
        colorBlendMode: BlendMode.srcATop,
      ),
      Text(
        team.displayName,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleMedium,
      ),
    ],
  );
}

class BadgeMedal extends StatefulWidget {
  const BadgeMedal(this.badge, {super.key, this.celebrate = false});
  final StopBadge badge;
  final bool celebrate;
  @override
  State<BadgeMedal> createState() => _BadgeMedalState();
}

class _BadgeMedalState extends State<BadgeMedal>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(vsync: this, value: 1);
  bool ready = false;
  bool get reduced => MediaQuery.disableAnimationsOf(context);
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduced) controller.value = 1;
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final badge = widget.badge;
    return Semantics(
      label: '${badge.name} badge',
      button: true,
      child: Tooltip(
        message: badge.name,
        child: InkWell(
          borderRadius: BorderRadius.circular(44),
          onTap: () {
            if (ready && !reduced) controller.forward(from: 0);
          },
          child: SizedBox.square(
            dimension: 80,
            child: Lottie.asset(
              'assets/animations/badges/${badge.animation}.json',
              controller: controller,
              repeat: false,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) =>
                  const Icon(Icons.workspace_premium, size: 48),
              onLoaded: (composition) {
                controller.duration = composition.duration;
                if (!ready && widget.celebrate && !reduced) {
                  controller.forward(from: 0);
                }
                ready = true;
              },
            ),
          ),
        ),
      ),
    );
  }
}

class StopBadgeCollection extends StatelessWidget {
  const StopBadgeCollection(this.badges, {super.key, this.stickers = false});
  final List<StopBadge> badges;
  final bool stickers;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        stickers ? 'Duck stickers' : 'Location badges',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 8),
      if (badges.isEmpty)
        Text(
          stickers
              ? 'Capture a stop to earn a duck sticker.'
              : 'No locations captured yet.',
        ),
      Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final badge in badges)
            SizedBox(
              width: 104,
              child: Column(
                children: [
                  BadgeMedal(badge, key: ValueKey(badge.id)),
                  Text(
                    badge.quantity > 1
                        ? '${badge.name} ×${badge.quantity}'
                        : badge.name,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
        ],
      ),
    ],
  );
}
