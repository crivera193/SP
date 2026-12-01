import 'package:shared_preferences/shared_preferences.dart';

/// Only locally cached profile data is available to Bluetooth.
class NearbyProfile {
  NearbyProfile(this.account);
  final String account;
  SharedPreferences? _prefs;
  static final handlePattern = RegExp(r'^[a-z][a-z0-9_]{2,19}$');
  static final stickerPattern = RegExp(
    r'^(duck|dragon|horse|plant|butterfly|cats)-(christmas|hearts|angry|happy|shiny)$',
  );
  String get _key => 'sp_nearby_profile_$account';
  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
  }

  String? get username => _prefs?.getString('$_key.name');
  List<String> get stickers =>
      _prefs?.getStringList('$_key.stickers') ?? const [];

  Future<void> remember(Map profile, Iterable<String> earned) async {
    await load();
    final name = profile['username'];
    if (name is String && handlePattern.hasMatch(name)) {
      await _prefs!.setString('$_key.name', name);
    } else if (profile['public_number'] is int) {
      await _prefs!.setString(
        '$_key.name',
        'trainer-${profile['public_number']}',
      );
    }
    await rememberStickers(earned);
  }

  Future<void> rememberStickers(Iterable<String> earned) async {
    await load();
    final combined = {...stickers, ...earned.where(stickerPattern.hasMatch)};
    await _prefs!.setStringList('$_key.stickers', combined.toList()..sort());
  }

  static bool validName(Object? value) =>
      value is String &&
      (handlePattern.hasMatch(value) ||
          RegExp(r'^trainer-[0-9]{1,19}$').hasMatch(value));
}
