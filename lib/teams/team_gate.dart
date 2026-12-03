import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../auth/registration_username_screen.dart';
import '../trainer/trainer_profile.dart';
import 'team_membership.dart';
import 'team_selection_screen.dart';

/// Lives below authentication; its navigator (including all game routes and
/// dialogs) is discarded with the authenticated account, preventing route leaks.
class TeamGate extends StatefulWidget {
  const TeamGate({
    super.key,
    required this.repository,
    required this.onSignOut,
    required this.child,
    this.offlineNearby,
    this.registrationTrainer,
  });
  final TeamRepository repository;
  final Future<void> Function() onSignOut;
  final Widget child;
  final Widget? offlineNearby;
  final TrainerRepository? registrationTrainer;
  @override
  State<TeamGate> createState() => _TeamGateState();
}

class _TeamGateState extends State<TeamGate> {
  late final TeamMembership membership;
  final _navigator = GlobalKey<NavigatorState>();
  @override
  void initState() {
    super.initState();
    membership = TeamMembership(widget.repository)..load();
  }

  @override
  void dispose() {
    membership.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TeamScope(
    membership: membership,
    child: PopScope<void>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = _navigator.currentState;
        if (navigator != null && navigator.canPop()) {
          await navigator.maybePop();
        } else if (defaultTargetPlatform == TargetPlatform.android) {
          // Only after the account's routes decline Back, delegate root exit
          // through Flutter's native hook, which backgrounds this Android task.
          await SystemNavigator.pop();
        }
      },
      child: Navigator(
        key: _navigator,
        restorationScopeId: 'team-navigation',
        onGenerateRoute: (settings) => MaterialPageRoute<void>(
          settings: settings,
          builder: (context) => ListenableBuilder(
            listenable: membership,
            builder: (context, _) {
              final trainer = widget.registrationTrainer;
              if (trainer != null &&
                  membership.phase != TeamPhase.loading &&
                  membership.phase != TeamPhase.error) {
                return RegistrationProfileGate(
                  repository: trainer,
                  onSignOut: widget.onSignOut,
                  child: widget.child,
                );
              }
              if (membership.phase == TeamPhase.assigned) return widget.child;
              if (membership.phase == TeamPhase.missing ||
                  membership.phase == TeamPhase.saving) {
                return TeamSelectionScreen(
                  membership: membership,
                  onSignOut: widget.onSignOut,
                );
              }
              return PopScope(
                canPop: false,
                child: Scaffold(
                  body: SafeArea(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (membership.phase == TeamPhase.loading) ...[
                              const CircularProgressIndicator(),
                              const SizedBox(height: 16),
                              const Text('Checking your team…'),
                            ] else ...[
                              Text(
                                membership.message!,
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 16),
                              FilledButton(
                                onPressed: membership.load,
                                child: const Text('Retry team check'),
                              ),
                              if (widget.offlineNearby != null)
                                widget.offlineNearby!,
                            ],
                            TextButton(
                              onPressed: () async {
                                try {
                                  await widget.onSignOut();
                                } catch (_) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Unable to sign out. Try again.',
                                        ),
                                      ),
                                    );
                                  }
                                }
                              },
                              child: const Text('Sign out'),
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
  );
}
