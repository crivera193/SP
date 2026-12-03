import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../teams/team_membership.dart';
import '../teams/game_team.dart';
import '../teams/team_selection_screen.dart';
import '../trainer/trainer_profile.dart';

class RegistrationProfileGate extends StatefulWidget {
  const RegistrationProfileGate({
    super.key,
    required this.repository,
    required this.child,
    required this.onSignOut,
  });
  final TrainerRepository repository;
  final Widget child;
  final Future<void> Function() onSignOut;
  @override
  State<RegistrationProfileGate> createState() =>
      _RegistrationProfileGateState();
}

class _RegistrationProfileGateState extends State<RegistrationProfileGate> {
  late Future<TrainerSnapshot> profile = widget.repository.load();
  bool usernameSaved = false;
  bool reviewingHats = false;
  GameTeam? draftHat;
  String draftName = '';

  Future<bool> save(String username) async {
    final membership = TeamScope.of(context);
    final hat = membership.team ?? draftHat!;
    final snapshot = await widget.repository.load();
    if (!mounted) return false;
    final p = snapshot.profile;
    if (p['username'] == null) {
      try {
        await widget.repository.save(
          username: username,
          name: p['display_name'] as String,
          bio: p['bio'] as String,
          major: p['major'] as String? ?? '',
          avatar:
              p['avatar_id'] as String? ??
              snapshot.avatars.first['id'] as String,
          revision: p['revision'] as int,
        );
      } on PostgrestException catch (error) {
        if (error.code == 'PT409' && error.message.contains('already taken')) {
          return false;
        }
        rethrow;
      }
    }
    if (!mounted) return false;
    if (membership.team == null) await membership.choose(hat);
    if (mounted) setState(() => usernameSaved = true);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final membership = TeamScope.of(context);
    return FutureBuilder<TrainerSnapshot>(
      future: profile,
      builder: (context, result) {
        if (result.hasError) {
          return Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () =>
                    setState(() => profile = widget.repository.load()),
                child: const Text('Retry trainer profile'),
              ),
            ),
          );
        }
        if (!result.hasData) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (usernameSaved || result.data!.profile['username'] != null) {
          if (membership.team != null) return widget.child;
          return TeamSelectionScreen(
            membership: membership,
            onSignOut: widget.onSignOut,
          );
        }
        final hat = membership.team ?? draftHat;
        if (hat == null || reviewingHats) {
          return TeamSelectionScreen(
            membership: membership,
            onSignOut: widget.onSignOut,
            selectedHat: hat,
            onSelected: (choice) => setState(() {
              draftHat = choice;
              reviewingHats = false;
            }),
          );
        }
        return RegistrationUsernameScreen(
          teamColor: hat.color,
          initialUsername: draftName,
          onBackToHats: (name) => setState(() {
            draftName = name;
            reviewingHats = true;
          }),
          saveUsername: save,
        );
      },
    );
  }
}

class RegistrationUsernameScreen extends StatefulWidget {
  const RegistrationUsernameScreen({
    super.key,
    required this.teamColor,
    required this.saveUsername,
    required this.onBackToHats,
    this.initialUsername = '',
  });
  final Color teamColor;
  final Future<bool> Function(String) saveUsername;
  final ValueChanged<String> onBackToHats;
  final String initialUsername;

  @override
  State<RegistrationUsernameScreen> createState() =>
      _RegistrationUsernameState();
}

class _RegistrationUsernameState extends State<RegistrationUsernameScreen> {
  late final _controller = TextEditingController(text: widget.initialUsername);
  bool _checking = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _continue() async {
    if (_checking) return;
    final username = _controller.text.trim().toLowerCase();
    if (!RegExp(r'^[a-z][a-z0-9_]{2,19}$').hasMatch(username)) {
      setState(() => _error = 'Use 3-20 characters, starting with a letter.');
      return;
    }
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final saved = await widget.saveUsername(username);
      if (mounted && !saved) {
        setState(() => _error = 'That username is already taken.');
      }
    } on PostgrestException catch (error) {
      if (mounted) {
        setState(
          () => _error =
              usernameFilterMessage(error) ??
              'Could not save your username. Try again.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not save your username. Try again.');
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const surface = Color(0xff10171f);
    const paper = Color(0xfff3ebd8);
    final color = widget.teamColor;
    final compact = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Theme(
      data: ThemeData(
        brightness: Brightness.dark,
        fontFamily: 'Inter',
        colorScheme: ColorScheme.fromSeed(
          seedColor: color,
          brightness: Brightness.dark,
          surface: surface,
        ),
      ),
      child: Scaffold(
        backgroundColor: surface,
        appBar: AppBar(
          backgroundColor: surface,
          automaticallyImplyLeading: false,
          titleSpacing: 8,
          title: TextButton.icon(
            onPressed: _checking
                ? null
                : () => widget.onBackToHats(_controller.text),
            style: TextButton.styleFrom(foregroundColor: paper),
            icon: const BackButtonIcon(),
            label: const Text('Back to hats'),
          ),
        ),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'What do they call you, cowboy?',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'DMSerifDisplay',
                        fontSize: 38,
                        height: 1.1,
                        color: paper,
                      ),
                    ),
                    SizedBox(
                      height: compact ? 104 : 210,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            colors: [
                              color.withValues(alpha: .55),
                              color.withValues(alpha: .18),
                              color.withValues(alpha: 0),
                            ],
                            stops: const [0, .45, 1],
                          ),
                        ),
                        child: Image.asset(
                          'assets/player/cowboy/vaquero-front.png',
                          semanticLabel: 'Forward-facing Vaquero',
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                    TextField(
                      controller: _controller,
                      onChanged: (_) {
                        if (_error != null) setState(() => _error = null);
                      },
                      enabled: !_checking,
                      autocorrect: false,
                      maxLength: 20,
                      style: const TextStyle(color: paper),
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _continue(),
                      decoration: InputDecoration(
                        labelText: 'Enter username:',
                        helperText: 'Letters, numbers, and underscores',
                        errorText: _error,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _checking ? null : _continue,
                      style: FilledButton.styleFrom(
                        backgroundColor: color,
                        foregroundColor: surface,
                      ),
                      child: Text(_checking ? 'Saving...' : 'Continue'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
