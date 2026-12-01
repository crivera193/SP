import 'dart:async';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'nearby_models.dart';
import 'nearby_profile.dart';

enum InviteState { idle, outgoing, incoming, opening, connected }

typedef Signal = Future<bool> Function(Map<String, Object?> frame);
typedef ChatLine = ({bool mine, bool sticker, String value});

/// One invitation is bound to one live BLE discovery link.
class PlayerChat {
  PlayerChat(
    this.username,
    this.device,
    this.central,
    this.signal,
    this.changed,
  );
  final String username, device;
  final bool central;
  final Signal signal;
  final void Function() changed;
  static const native = MethodChannel('sp/player_socket');
  InviteState state = InviteState.idle;
  String? id, notice;
  Timer? _timeout;
  DateTime? _lastIncoming;
  final messages = <ChatLine>[];
  bool sending = false;
  String? _connecting;

  void _start(String request, InviteState phase) {
    id = request;
    state = phase;
    notice = null;
    messages.clear();
    _timeout?.cancel();
    _timeout = Timer(
      const Duration(seconds: 45),
      () => unawaited(end('Connection request expired.')),
    );
    changed();
  }

  Future<void> request() async {
    if (state != InviteState.idle) return;
    final token = NearbyProtocol.randomId();
    _start(token, InviteState.outgoing);
    if (!await signal({'type': 'player_invite', 'id': token}) && id == token) {
      await end('Request could not be sent.', notifyPeer: false);
    }
  }

  Future<void> receive(String type, String token, Object? psm) async {
    if (type == 'player_invite') {
      if (token == id) return;
      // Both players can tap at once. Keep the same invitation on both phones.
      if (state == InviteState.outgoing && token.compareTo(id!) < 0) {
        await end(null, notifyPeer: false);
      }
      if (state != InviteState.idle ||
          (_lastIncoming != null &&
              DateTime.now().difference(_lastIncoming!) <
                  const Duration(seconds: 5))) {
        await signal({'type': 'player_end', 'id': token});
        return;
      }
      _lastIncoming = DateTime.now();
      _start(token, InviteState.incoming);
      return;
    }
    if (id != token) return;
    if (type == 'player_end') {
      await end('Connection ended.', notifyPeer: false);
      return;
    }
    if (type == 'player_accept' && state == InviteState.outgoing) {
      _start(token, InviteState.opening);
      if (!central) await _listen(token);
    } else if (type == 'player_port' &&
        state == InviteState.opening &&
        central &&
        psm is int &&
        psm > 0 &&
        psm <= 65535) {
      if (_connecting != token) {
        _connecting = token;
        unawaited(_connect(token, psm));
      }
    }
  }

  Future<void> _connect(String token, int psm) async {
    try {
      await native.invokeMethod<void>('connect', {
        'id': token,
        'device': device,
        'psm': psm,
      });
    } catch (_) {
      if (id == token) await end('Bluetooth connection failed.');
    } finally {
      if (_connecting == token) _connecting = null;
    }
  }

  Future<void> accept() async {
    if (state != InviteState.incoming) return;
    final token = id!;
    _start(token, InviteState.opening);
    if (!await signal({'type': 'player_accept', 'id': token})) {
      if (id == token) await end('Could not accept request.');
      return;
    }
    if (!central && id == token) await _listen(token);
  }

  Future<void> _listen(String token) async {
    try {
      final port = await native.invokeMethod<int>('listen', {
        'id': token,
        'device': device,
      });
      if (id != token) return;
      if (port == null ||
          !await signal({'type': 'player_port', 'id': token, 'psm': port})) {
        if (id == token) await end('Bluetooth connection failed.');
      }
    } catch (_) {
      if (id == token) await end('Bluetooth connection failed.');
    }
  }

  void event(String status, Object? body) {
    if (status == 'closed') {
      unawaited(end('Bluetooth disconnected.', notifyPeer: false));
      return;
    }
    if (status == 'connected' && state == InviteState.opening) {
      _timeout?.cancel();
      state = InviteState.connected;
      changed();
      return;
    }
    if (state != InviteState.connected ||
        status != 'message' ||
        body is! String ||
        body.length > 4096)
      return;
    try {
      final data = jsonDecode(body);
      if (data is! Map || data['value'] is! String) return;
      final value = data['value'] as String;
      if (data['kind'] == 'text' &&
          value.trim().isNotEmpty &&
          value.length <= 500) {
        _add(false, false, value);
      } else if (data['kind'] == 'sticker' &&
          NearbyProfile.stickerPattern.hasMatch(value)) {
        _add(false, true, value);
      }
    } on FormatException {
      return;
    }
  }

  void _add(bool mine, bool sticker, String value) {
    if (messages.length >= 100) messages.removeAt(0);
    messages.add((mine: mine, sticker: sticker, value: value));
    changed();
  }

  Future<bool> send(
    String value, {
    required bool sticker,
    required List<String> earned,
  }) async {
    if (state != InviteState.connected ||
        sending ||
        value.trim().isEmpty ||
        value.length > 500 ||
        (sticker &&
            (!NearbyProfile.stickerPattern.hasMatch(value) ||
                !earned.contains(value))))
      return false;
    final token = id;
    sending = true;
    changed();
    try {
      await native.invokeMethod<void>('send', {
        'id': token,
        'body': jsonEncode({
          'kind': sticker ? 'sticker' : 'text',
          'value': value,
        }),
      });
      if (id != token) return false;
      _add(true, sticker, value);
      return true;
    } catch (_) {
      if (id == token) await end('Message could not be sent.');
      return false;
    } finally {
      sending = false;
      changed();
    }
  }

  Future<void> end(String? message, {bool notifyPeer = true}) async {
    final token = id;
    _timeout?.cancel();
    id = null;
    state = InviteState.idle;
    notice = message;
    messages.clear();
    changed();
    if (token == null) return;
    final closing = native
        .invokeMethod<void>('close', {'id': token})
        .catchError((Object _) {});
    if (notifyPeer) await signal({'type': 'player_end', 'id': token});
    await closing;
  }
}
