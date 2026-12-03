import 'dart:math' as math;

import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'game_team.dart';
import 'team_membership.dart';
import 'team_selection_game.dart';

const _paper = Color(0xfff3ebd8);
const _muted = Color(0xffbfc4c9);

class TeamSelectionScreen extends StatefulWidget {
  const TeamSelectionScreen({
    super.key,
    required this.membership,
    required this.onSignOut,
    this.onSelected,
    this.selectedHat,
  });

  final TeamMembership membership;
  final Future<void> Function() onSignOut;
  final ValueChanged<GameTeam>? onSelected;
  final GameTeam? selectedHat;

  @override
  State<TeamSelectionScreen> createState() => _TeamSelectionScreenState();
}

class _TeamSelectionScreenState extends State<TeamSelectionScreen>
    with WidgetsBindingObserver {
  late TeamSelectionGame _game;
  final _choicesScroll = ScrollController();

  bool _dialogOpen = false;
  bool _signingOut = false;
  bool _sceneFailed = false;
  int _assetAttempt = 0;

  List<GameTeam> get _hats {
    final saved = widget.membership.team;
    return saved == null ? widget.membership.choices : [saved];
  }

  TeamSelectionGame _createGame() => TeamSelectionGame(
    teams: _hats,
    onAssetError: () {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() => _sceneFailed = true);
        }
      });
    },
  );

  @override
  void initState() {
    super.initState();
    _game = _createGame();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(covariant TeamSelectionScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _game.teams = _hats;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _game.reducedMotion =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_dialogOpen) {
      _game.resumeEngine();
    } else {
      _game.pauseEngine();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _choicesScroll.dispose();
    super.dispose();
  }

  void _retryScene() {
    setState(() {
      _sceneFailed = false;
      _game = _createGame()
        ..reducedMotion =
            MediaQuery.disableAnimationsOf(context) ||
            MediaQuery.accessibleNavigationOf(context);
      _assetAttempt++;
    });
  }

  Future<void> _inspect(GameTeam team) async {
    if (_dialogOpen || widget.membership.busy || _signingOut) {
      return;
    }

    _dialogOpen = true;
    _game.pauseEngine();

    final preview = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      barrierDismissible: false,
      builder: (_) => Theme(
        data: ThemeData(
          useMaterial3: true,
          brightness: Brightness.dark,
          fontFamily: 'Inter',
          colorScheme: ColorScheme.fromSeed(
            seedColor: team.color,
            brightness: Brightness.dark,
          ),
        ),
        child: TeamConfirmationDialog(
          team: team,
          membership: widget.membership,
          preview: widget.onSelected != null,
        ),
      ),
    );

    if (!mounted) return;

    _dialogOpen = false;
    if (preview == true) {
      widget.onSelected!(team);
      return;
    }

    if (WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      _game.resumeEngine();
    }
  }

  Future<void> _signOut() async {
    if (_signingOut || widget.membership.busy) return;

    setState(() => _signingOut = true);

    try {
      await widget.onSignOut();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to sign out. Try again.')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _signingOut = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Theme(
          data: Theme.of(context).copyWith(
            brightness: Brightness.dark,
            colorScheme: ColorScheme.fromSeed(
              seedColor: _paper,
              brightness: Brightness.dark,
              surface: const Color(0xff10171f),
            ),
            textTheme: Theme.of(context).textTheme.apply(
              fontFamily: 'Inter',
              bodyColor: _paper,
              displayColor: _paper,
            ),
          ),
          child: Scaffold(
            backgroundColor: const Color(0xff10171f),
            body: SafeArea(
              child: LayoutBuilder(
                builder: (context, viewport) {
                  return SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: viewport.maxHeight,
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 620),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(18, 8, 18, 22),
                            child: Column(
                              children: [
                                // Top bar
                                Row(
                                  children: [
                                    const Text(
                                      'UTRGV-GO',
                                      style: TextStyle(
                                        color: _muted,
                                        letterSpacing: 2,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const Spacer(),
                                    TextButton.icon(
                                      onPressed:
                                          _signingOut || widget.membership.busy
                                          ? null
                                          : _signOut,
                                      icon: const Icon(Icons.logout, size: 16),
                                      label: const Text('Sign out'),
                                    ),
                                  ],
                                ),

                                const SizedBox(height: 22),

                                const Text(
                                  ' ',
                                  style: TextStyle(
                                    color: _muted,
                                    letterSpacing: 2.5,
                                    fontSize: 11,
                                  ),
                                ),

                                const SizedBox(height: 12),

                                Text(
                                  widget.membership.team == null
                                      ? 'Choose your team'
                                      : 'Your team',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontFamily: 'DMSerifDisplay',
                                    fontSize: 38,
                                    height: 1.1,
                                  ),
                                ),

                                const SizedBox(height: 14),

                                if (widget.membership.team == null)
                                  const Text(
                                    'What kind of Vaquero are you?',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: _muted,
                                      height: 1.6,
                                      fontSize: 14,
                                    ),
                                  ),

                                const SizedBox(height: 16),

                                _buildTeamChoices(),

                                const SizedBox(height: 24),

                                const SizedBox(height: 8),

                                const SizedBox(height: 6),

                                if (widget.membership.message
                                    case final message?)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 16),
                                    child: Text(
                                      message,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(color: _paper),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTeamChoices() {
    return LayoutBuilder(
      builder: (context, bounds) {
        final teams = _hats;

        if (teams.isEmpty) {
          return const SizedBox.shrink();
        }

        final width = teams.length <= 3
            ? bounds.maxWidth
            : math.max(bounds.maxWidth, teams.length * 118.0);

        final scrolls = width > bounds.maxWidth;

        return Column(
          children: [
            if (scrolls)
              const Text(
                'Swipe to see all teams.',
                style: TextStyle(color: _muted, fontSize: 12),
              ),

            Scrollbar(
              controller: _choicesScroll,
              thumbVisibility: scrolls,
              child: SingleChildScrollView(
                controller: _choicesScroll,
                scrollDirection: Axis.horizontal,
                physics: scrolls ? null : const NeverScrollableScrollPhysics(),
                child: SizedBox(
                  width: width,
                  child: Column(
                    children: [
                      LayoutBuilder(
                        builder: (context, sceneBounds) {
                          final height = (sceneBounds.maxWidth * 1.05).clamp(
                            310.0,
                            490.0,
                          );

                          return SizedBox(
                            height: height,
                            child: Stack(
                              children: [
                                ExcludeSemantics(
                                  child: IgnorePointer(
                                    child: GameWidget<TeamSelectionGame>(
                                      key: ValueKey(_assetAttempt),
                                      game: _game,
                                      loadingBuilder: (_) => const Center(
                                        child: CircularProgressIndicator(),
                                      ),
                                      errorBuilder: (_, _) => Center(
                                        child: TextButton(
                                          onPressed: _retryScene,
                                          child: const Text(
                                            'Scene unavailable · Retry',
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),

                                // Tappable areas over the floating hats.
                                for (var i = 0; i < teams.length; i++)
                                  Positioned(
                                    left:
                                        sceneBounds.maxWidth * i / teams.length,
                                    width: sceneBounds.maxWidth / teams.length,
                                    top: 0,
                                    bottom: 0,
                                    child: Semantics(
                                      button: true,
                                      label:
                                          '${teams[i].displayName}, '
                                          '${teams[i].colorName}. '
                                          'View team information.',
                                      child: Tooltip(
                                        message:
                                            'Learn about ${teams[i].displayName}',
                                        child: Material(
                                          color: Colors.transparent,
                                          child: InkWell(
                                            key: ValueKey(
                                              'team-${teams[i].id}',
                                            ),
                                            excludeFromSemantics: true,
                                            borderRadius: BorderRadius.circular(
                                              18,
                                            ),
                                            onTap: widget.membership.busy
                                                ? null
                                                : () => _inspect(teams[i]),
                                            child: const SizedBox.expand(),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),

                                if (_sceneFailed)
                                  Positioned.fill(
                                    child: ColoredBox(
                                      color: const Color(0xff10171f),
                                      child: Center(
                                        child: TextButton(
                                          onPressed: _retryScene,
                                          child: const Text(
                                            'Scene unavailable · Retry',
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),

                      // Team names below the hats.
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final team in teams)
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                child: TextButton(
                                  onPressed: widget.membership.busy
                                      ? null
                                      : () => _inspect(team),
                                  style: TextButton.styleFrom(
                                    foregroundColor: team.color,
                                    backgroundColor:
                                        team.id == widget.selectedHat?.id
                                        ? team.color.withValues(alpha: .15)
                                        : null,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 2,
                                      vertical: 12,
                                    ),
                                  ),
                                  child: Text(
                                    team.displayName,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      height: 1.4,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

// ======================================================
// TEAM CONFIRMATION CARD
// ======================================================

class TeamConfirmationDialog extends StatelessWidget {
  const TeamConfirmationDialog({
    super.key,
    required this.team,
    required this.membership,
    this.preview = false,
  });

  final GameTeam team;
  final bool preview;
  final TeamMembership membership;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: membership,
      builder: (context, _) {
        return PopScope(
          canPop: !membership.busy,
          child: AlertDialog(
            backgroundColor: const Color(0xff19232d),

            // Compact card spacing.
            titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
            contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
            actionsPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),

            title: Text(
              team.displayName,
              style: TextStyle(
                color: team.color,
                fontFamily: 'DMSerifDisplay',
                fontSize: 27,
              ),
            ),

            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${team.colorName} team',
                    style: TextStyle(
                      color: team.color,
                      fontWeight: FontWeight.w600,
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Team description from Supabase.
                  Text(
                    team.description,
                    style: const TextStyle(color: _paper, height: 1.6),
                  ),

                  if (membership.message case final message?)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          message,
                          style: const TextStyle(color: _paper),
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // Keep both buttons and their original behavior.
            actions: [
              TextButton(
                onPressed: membership.busy
                    ? null
                    : () => Navigator.of(context).pop(),
                child: const Text(
                  'Choose another',
                  style: TextStyle(color: _paper),
                ),
              ),

              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: team.color,
                  foregroundColor: const Color(0xff10171f),
                ),
                onPressed:
                    membership.busy || membership.phase == TeamPhase.error
                    ? null
                    : () async {
                        if (preview) {
                          Navigator.of(context).pop(true);
                          return;
                        }
                        await membership.choose(team);

                        if (context.mounted &&
                            membership.phase == TeamPhase.assigned) {
                          Navigator.of(context).pop();
                        }
                      },
                child: membership.busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(
                        membership.team == null ? 'Choose team' : 'Continue',
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}
