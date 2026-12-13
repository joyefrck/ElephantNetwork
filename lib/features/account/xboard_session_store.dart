import 'package:fl_clash/common/data_mutation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract interface class SecureKeyValueStore {
  Future<String?> read(String key);

  Future<void> write(String key, String value);

  Future<void> delete(String key);
}

abstract interface class LegacyTokenStore {
  Future<String?> readToken();

  Future<void> deleteToken();
}

class PlatformSecureKeyValueStore implements SecureKeyValueStore {
  PlatformSecureKeyValueStore({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(
              sharedPreferencesName: 'elephant_network_secure_storage',
              preferencesKeyPrefix: 'elephant_network',
            ),
            mOptions: _UnsignedMacOsOptions(),
          );

  final FlutterSecureStorage _storage;

  @override
  Future<void> delete(String key) => _storage.delete(key: key);

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) {
    return _storage.write(key: key, value: value);
  }
}

class _UnsignedMacOsOptions extends MacOsOptions {
  const _UnsignedMacOsOptions()
    : super(
        accessibility: KeychainAccessibility.first_unlock,
        // Unsigned desktop builds cannot use the data-protection keychain
        // without a provisioned keychain access group. The classic macOS
        // Keychain still encrypts the token at rest and supports ad-hoc builds.
        usesDataProtectionKeychain: false,
      );

  @override
  Map<String, String> toMap() => {
    ...super.toMap(),
    // flutter_secure_storage_darwin 0.2.x reads this legacy spelling while
    // newer releases read `usesDataProtectionKeychain` from super.toMap().
    'useDataProtectionKeyChain': 'false',
  };
}

class SharedPreferencesLegacyTokenStore implements LegacyTokenStore {
  const SharedPreferencesLegacyTokenStore();

  static const _tokenKey = 'auth_token';

  @override
  Future<void> deleteToken() async {
    final preferences = await SharedPreferences.getInstance();
    if (!await preferences.remove(_tokenKey)) {
      throw StateError('legacy_clear_failed');
    }
  }

  static const _blocked = 'xboard.restore_blocked';

  Future<bool> blocked() async {
    return (await SharedPreferences.getInstance()).getBool(_blocked) ?? false;
  }

  Future<void> block(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setBool(_blocked, value)) {
      throw StateError('restore_guard_failed');
    }
  }

  @override
  Future<String?> readToken() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getString(_tokenKey);
  }
}

class XboardSessionStore {
  XboardSessionStore({
    SecureKeyValueStore? secureStore,
    LegacyTokenStore? legacyStore,
  }) : _secureStore = secureStore ?? PlatformSecureKeyValueStore(),
       _legacyStore = legacyStore ?? const SharedPreferencesLegacyTokenStore();

  static const _tokenKey = 'xboard.auth_token.v2';
  static const _emailKey = 'xboard.account_email.v1';

  final SecureKeyValueStore _secureStore;
  final LegacyTokenStore _legacyStore;

  final _writes = DataMutationQueue();
  bool _blocked = false;
  int _revision = 0;

  SharedPreferencesLegacyTokenStore? get _guard =>
      _legacyStore is SharedPreferencesLegacyTokenStore ? _legacyStore : null;

  Future<String?> readToken() async {
    final revision = _revision;
    if (_blocked || await _guard?.blocked() == true) return null;
    final secure = await _secureStore.read(_tokenKey);
    if (revision != _revision) return null;
    if (secure != null) return secure.trim().isEmpty ? null : secure;
    final legacy = await _legacyStore.readToken();
    if (legacy == null || legacy.trim().isEmpty || revision != _revision) {
      return null;
    }
    await _writes.run(() async {
      if (revision != _revision) return;
      await _secureStore.write(_tokenKey, legacy);
      await _legacyStore.deleteToken();
    });
    return revision == _revision ? legacy : null;
  }

  Future<String?> readEmail() => _secureStore.read(_emailKey);

  Future<void> saveEmail(String email) async {
    if (email.trim().isEmpty) throw ArgumentError('email');
    await _writes.run(() => _secureStore.write(_emailKey, email.trim()));
  }

  Future<void> saveToken(String token) => _save(token, null);

  Future<void> saveSession(
    String token,
    String email, {
    bool Function()? isCurrent,
  }) {
    if (email.trim().isEmpty) throw ArgumentError('email');
    return _save(token, email.trim(), isCurrent: isCurrent);
  }

  Future<void> _save(
    String token,
    String? email, {
    bool Function()? isCurrent,
  }) async {
    if (token.trim().isEmpty) throw ArgumentError('token');
    final revision = ++_revision;
    bool current() => revision == _revision && (isCurrent?.call() ?? true);
    await _writes.run(() async {
      if (!current()) return;
      _blocked = true;
      await _guard?.block(true);
      if (!current()) return;
      await _secureStore.write(_tokenKey, token);
      if (!current()) return;
      await _legacyStore.deleteToken();
      if (email != null && current()) {
        await _secureStore.write(_emailKey, email);
      }
      if (!current()) return;
      await _guard?.block(false);
      if (current()) {
        _blocked = false;
      } else {
        await _guard?.block(true);
      }
    });
  }

  Future<void> clear() async {
    _revision++;
    _blocked = true;
    await Future.wait([
      if (_guard != null) _guard!.block(true),
      _legacyStore.deleteToken(),
      _writes.run(() async {
        try {
          await _secureStore.delete(_tokenKey);
        } catch (_) {
          await _secureStore.write(_tokenKey, '');
          rethrow;
        }
      }),
    ]);
  }
}
