import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../teams/game_team.dart';
import 'stop_badges.dart';

class TrainerCardScreen extends StatefulWidget {
  const TrainerCardScreen({
    super.key,
    required this.profileNumber,
    this.loadCard,
  });
  final int profileNumber;
  final Future<Map<String, dynamic>> Function(int)? loadCard;
  @override
  State<TrainerCardScreen> createState() => _TrainerCardScreenState();
}

class _TrainerCardScreenState extends State<TrainerCardScreen> {
  late Future<Map<String, dynamic>> card = load();
  Future<Map<String, dynamic>> load() async {
    if (widget.loadCard case final loader?) return loader(widget.profileNumber);
    final client = Supabase.instance.client;
    final user = client.auth.currentUser?.id;
    if (user == null) throw StateError('Sign-in required.');
    final result = await client
        .rpc(
          'sp_trainer_card',
          params: {'profile_number': widget.profileNumber},
        )
        .timeout(const Duration(seconds: 20));
    if (user != client.auth.currentUser?.id) {
      throw StateError('Account changed.');
    }
    return Map<String, dynamic>.from(result as Map);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Trainer profile')),
    body: SafeArea(
      child: FutureBuilder<Map<String, dynamic>>(
        future: card,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!snapshot.hasData) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('This trainer profile is unavailable.'),
                  TextButton(
                    onPressed: () => setState(() => card = load()),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            );
          }
          final data = snapshot.requireData;
          final team = GameTeam.fromJson(
            Map<String, dynamic>.from(data['team'] as Map),
          );
          final major = data['major'] as String;
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Text(
                        '@${data['username']}',
                        style: Theme.of(context).textTheme.headlineSmall,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      TeamHat(team),
                      Text(
                        major.isEmpty ? 'Major undeclared' : 'Major: $major',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 6),
                      Text('Trainer level ${data['level']}'),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              StopBadgeCollection(
                StopBadge.list(data['duck_stickers']),
                stickers: true,
              ),
              const SizedBox(height: 16),
              StopBadgeCollection(StopBadge.list(data['badges'])),
            ],
          );
        },
      ),
    ),
  );
}
