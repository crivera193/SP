import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../screens/main_screen.dart';
import 'login_screen.dart';
import 'registration_username_screen.dart';
import '../trainer/trainer_profile.dart';
import '../teams/team_gate.dart';
import '../teams/team_membership.dart';
import '../nearby/offline_nearby_entry.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});
  @override
  Widget build(BuildContext context) {
    final client = Supabase.instance.client;
    return StreamBuilder<AuthState>(
      stream: client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          final cachedUser = client.auth.currentUser;
          return Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (cachedUser != null &&
                      StudentEmail.isEligible(cachedUser.email ?? ''))
                    OfflineNearbyEntry(
                      key: ValueKey('bluetooth-${cachedUser.id}'),
                      account: cachedUser.id,
                    ),
                  TextButton(
                    onPressed: () async {
                      await client.auth.signOut();
                    },
                    child: const Text(
                      'Session unavailable. Sign out and try again.',
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        final user =
            (snapshot.hasData
                    ? snapshot.data?.session
                    : client.auth.currentSession)
                ?.user;
        if (user == null) return const LoginScreen();
        if (!StudentEmail.isEligible(user.email ?? '')) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Use a .edu email account to enter campus exploration.',
                    ),
                    TextButton(
                      onPressed: () async {
                        await client.auth.signOut();
                      },
                      child: const Text('Return to sign in'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        return TeamGate(
          key: ValueKey(user.id),
          repository: SupabaseTeamRepository(client, user.id),
          onSignOut: client.auth.signOut,
          offlineNearby: OfflineNearbyEntry(
            key: ValueKey('bluetooth-${user.id}'),
            account: user.id,
          ),
          child: user.userMetadata?['team_first_registration'] == true
              ? RegistrationProfileGate(repository: SupabaseTrainerRepository(client), child: const MainScreen())
              : const MainScreen(),
        );
      },
    );
  }
}
