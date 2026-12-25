import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class StoredSession {
  const StoredSession({required this.access, required this.refresh, required this.userId});
  final String access, refresh, userId;
}

abstract interface class TokenStore {
  Future<StoredSession?> read();
  Future<void> write(StoredSession? session);
}

/// Trousseau iOS ou Keystore Android : les jetons ne sont jamais écrits en clair.
class SecureTokenStore implements TokenStore {
  static const _key = 'session';
  final _storage = const FlutterSecureStorage();

  @override
  Future<StoredSession?> read() async {
    final raw = await _storage.read(key: _key);
    if (raw == null) return null;
    final json = jsonDecode(raw);
    return StoredSession(access: json['access'], refresh: json['refresh'], userId: json['userId']);
  }

  @override
  Future<void> write(StoredSession? session) => session == null
      ? _storage.delete(key: _key)
      : _storage.write(
          key: _key,
          value: jsonEncode({'access': session.access, 'refresh': session.refresh, 'userId': session.userId}),
        );
}
