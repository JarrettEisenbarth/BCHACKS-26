import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'user.dart';

/// Persists the local device's [LocalUser] (generated user ID, public profile,
/// and private X25519 key) in local-only storage.
///
/// When a new user opens the app for the first time, [loadOrCreate]
/// automatically generates a new UUID v4 `userId` and X25519 key pair and saves
/// them locally. Subsequent launches restore the same [LocalUser] so the device
/// keeps its identity and can continue decrypting messages addressed to it.
class LocalUserStore {
  static const String _userKey = 'local_user_json';
  static const String _privateKeyKey = 'local_user_private_key';

  final SharedPreferences? _prefs;

  const LocalUserStore([this._prefs]);

  Future<SharedPreferences> _getPrefs() async =>
      _prefs ?? await SharedPreferences.getInstance();

  /// Loads the existing [LocalUser] from local storage, or automatically
  /// generates and persists a new one if this is a new user.
  Future<LocalUser> loadOrCreate({String defaultName = ''}) async {
    final prefs = await _getPrefs();
    final userJsonString = prefs.getString(_userKey);
    final privateKeyBase64 = prefs.getString(_privateKeyKey);

    if (userJsonString != null && privateKeyBase64 != null) {
      final user = User.fromJson(
        jsonDecode(userJsonString) as Map<String, dynamic>,
      );
      return LocalUser.fromPrivateKey(
        user: user,
        privateKeyBase64: privateKeyBase64,
      );
    }

    final localUser = await LocalUser.generate(name: defaultName);
    await save(localUser);
    return localUser;
  }

  /// Saves [localUser]'s profile and private key to local device storage.
  Future<void> save(LocalUser localUser) async {
    final prefs = await _getPrefs();
    final privateKey = await localUser.exportPrivateKey();
    await prefs.setString(_userKey, jsonEncode(localUser.user.toJson()));
    await prefs.setString(_privateKeyKey, privateKey);
  }

  /// Clears the stored local identity so the next [loadOrCreate] call assigns
  /// a brand-new user ID and key pair.
  Future<void> clear() async {
    final prefs = await _getPrefs();
    await prefs.remove(_userKey);
    await prefs.remove(_privateKeyKey);
  }
}
