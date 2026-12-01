import 'dart:async';
import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'player_chat.dart';

class PlayerChatTile extends StatefulWidget {
  const PlayerChatTile({super.key, required this.chat, required this.earned});
  final PlayerChat chat;
  final List<String> earned;
  @override
  State<PlayerChatTile> createState() => _PlayerChatTileState();
}

class _PlayerChatTileState extends State<PlayerChatTile> {
  final draft = TextEditingController();
  @override
  void dispose() {
    draft.dispose();
    super.dispose();
  }

  Future<void> sendText() async {
    final text = draft.text.trim();
    if (await widget.chat.send(text, sticker: false, earned: widget.earned) &&
        mounted &&
        draft.text.trim() == text)
      draft.clear();
  }

  Widget sticker(String id, double size) => Semantics(
    label: id.split('-').join(' '),
    child: Lottie.asset(
      'assets/animations/badges/$id.json',
      width: size,
      height: size,
      repeat: false,
    ),
  );
  @override
  Widget build(BuildContext context) {
    final chat = widget.chat;
    final name = chat.username;
    final controls = <Widget>[];
    switch (chat.state) {
      case InviteState.idle:
        controls.add(
          TextButton(
            onPressed: () => unawaited(chat.request()),
            child: Text('Connect to @$name'),
          ),
        );
        if (chat.notice != null) controls.add(Text(chat.notice!));
      case InviteState.incoming:
        controls.addAll([
          Text('$name wants to connect'),
          Wrap(
            children: [
              FilledButton(
                onPressed: () => unawaited(chat.accept()),
                child: const Text('Accept'),
              ),
              TextButton(
                onPressed: () => unawaited(chat.end('Request declined.')),
                child: const Text('Decline'),
              ),
            ],
          ),
        ]);
      case InviteState.outgoing:
      case InviteState.opening:
        controls.addAll([
          Text(
            chat.state == InviteState.outgoing
                ? 'Waiting for @$name'
                : 'Connecting to @$name',
          ),
          TextButton(
            onPressed: () => unawaited(chat.end(null)),
            child: const Text('Cancel'),
          ),
        ]);
      case InviteState.connected:
        controls.addAll([
          Text('Connected to @$name'),
          for (final message in chat.messages)
            Align(
              alignment: message.mine
                  ? Alignment.centerRight
                  : Alignment.centerLeft,
              child: message.sticker
                  ? sticker(message.value, 64)
                  : Text(message.value),
            ),
          TextField(
            controller: draft,
            maxLength: 500,
            decoration: const InputDecoration(labelText: 'Message'),
            onSubmitted: (_) => unawaited(sendText()),
          ),
          Wrap(
            children: [
              FilledButton(
                onPressed: chat.sending ? null : () => unawaited(sendText()),
                child: const Text('Send'),
              ),
              if (widget.earned.isNotEmpty)
                PopupMenuButton<String>(
                  tooltip: 'Send earned sticker',
                  enabled: !chat.sending,
                  onSelected: (id) => unawaited(
                    chat.send(id, sticker: true, earned: widget.earned),
                  ),
                  itemBuilder: (_) => [
                    for (final id in widget.earned)
                      PopupMenuItem(
                        value: id,
                        child: Row(
                          children: [
                            sticker(id, 42),
                            const SizedBox(width: 8),
                            Text(id.split('-').join(' ')),
                          ],
                        ),
                      ),
                  ],
                  child: const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text('Stickers'),
                  ),
                ),
              TextButton(
                onPressed: () => unawaited(chat.end('Disconnected.')),
                child: const Text('Disconnect'),
              ),
            ],
          ),
        ]);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: controls,
      ),
    );
  }
}
