import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

final credentialStoreProvider = Provider((ref) => CredentialStore());
final credentialStorageErrorProvider = StateProvider<bool>((ref) => false);
final credentialsClearedProvider = StateProvider<bool>((ref) => false);

/// Never copies legacy plaintext values into secure storage.
Future<bool> clearPlaintextCredentials(SharedPreferences prefs) async {
  var cleared = false;
  for (final key in ['openAiApiKey', 'deepSeekApiKey']) {
    if (prefs.containsKey(key)) {
      if (!await prefs.remove(key)) throw const CredentialStorageException();
      cleared = true;
    }
  }
  return cleared;
}

class CredentialStorageException implements Exception {
  const CredentialStorageException();
  @override
  String toString() => 'Secure credential storage is unavailable.';
}

class CredentialStore {
  CredentialStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;

  Future<String> read(String key) async {
    try {
      return await _storage.read(key: key) ?? '';
    } catch (_) {
      throw const CredentialStorageException();
    }
  }

  Future<void> save(String key, String value) async {
    try {
      if (value.isEmpty) {
        await _storage.delete(key: key);
      } else {
        await _storage.write(key: key, value: value);
      }
    } catch (_) {
      throw const CredentialStorageException();
    }
  }
}
