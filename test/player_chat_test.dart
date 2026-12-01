import 'package:campus_app/nearby/player_chat.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final senderIsCentral in [true, false]) {
    test(
      'accepted BLE chat works without a second socket (central sender: $senderIsCentral)',
      () async {
        final toReceiver = <Map<String, Object?>>[];
        final toSender = <Map<String, Object?>>[];
        final sender = PlayerChat('receiver', 'peer-b', senderIsCentral, (
          frame,
        ) async {
          toReceiver.add(frame);
          return true;
        }, () {});
        final receiver = PlayerChat('sender', 'peer-a', !senderIsCentral, (
          frame,
        ) async {
          toSender.add(frame);
          return true;
        }, () {});
        Future<void> deliver(
          PlayerChat target,
          List<Map<String, Object?>> queue,
        ) {
          final frame = queue.removeAt(0);
          return target.receive(
            frame['type'] as String,
            frame['id'] as String,
            frame['psm'],
            bleChat: frame['ble_chat'] == 1,
            message: frame['body'],
          );
        }

        await sender.request();
        await deliver(receiver, toReceiver);
        await receiver.receive(
          'player_message',
          sender.id!,
          null,
          message: '{"kind":"text","value":"too early"}',
        );
        expect(receiver.messages, isEmpty);
        await receiver.accept();
        await deliver(sender, toSender);
        await deliver(receiver, toReceiver);
        expect([
          sender.state,
          receiver.state,
        ], everyElement(InviteState.connected));
        final text = '\u{1F434}' * 250;
        expect(await sender.send(text, sticker: false, earned: []), isTrue);
        await deliver(receiver, toReceiver);
        expect(receiver.messages.single.value, text);
        expect(
          await receiver.send('duck-happy', sticker: true, earned: []),
          isFalse,
        );
        expect(
          await receiver.send(
            'duck-happy',
            sticker: true,
            earned: ['duck-happy'],
          ),
          isTrue,
        );
        await deliver(sender, toSender);
        expect(sender.messages.last.value, 'duck-happy');
        await receiver.end(null);
        await deliver(sender, toSender);
        expect(sender.state, InviteState.idle);
      },
    );
  }
  test(
    'an invitation gates Bluetooth messages and earned sticker sharing',
    () async {
      final calls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(PlayerChat.native, (call) async {
        calls.add(call);
        return call.method == 'listen' ? 129 : null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(PlayerChat.native, null),
      );
      final signals = <Map<String, Object?>>[];
      final chat = PlayerChat('cowboy', 'remote', false, (frame) async {
        signals.add(frame);
        return true;
      }, () {});
      const id = 'e886286c-fdad-43be-bb1d-5ef87ef4a77c';
      await chat.receive('player_invite', id, null);
      expect(chat.state, InviteState.incoming);
      expect(await chat.send('hello', sticker: false, earned: []), isFalse);
      expect(calls, isEmpty);
      await chat.accept();
      expect(signals.map((frame) => frame['type']), [
        'player_accept',
        'player_port',
      ]);
      expect(calls.single.method, 'listen');
      chat.event('connected', null);
      expect(await chat.send('hello', sticker: false, earned: []), isTrue);
      expect(await chat.send('duck-happy', sticker: true, earned: []), isFalse);
      expect(
        await chat.send('duck-happy', sticker: true, earned: ['duck-happy']),
        isTrue,
      );
      chat.event('message', '{"kind":"text","value":"howdy"}');
      expect(chat.messages.last.value, 'howdy');
      await chat.end(null);
      expect(chat.state, InviteState.idle);
      expect(chat.messages, isEmpty);
    },
  );
}
