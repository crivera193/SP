import 'package:campus_app/nearby/player_chat.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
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
