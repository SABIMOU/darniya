import 'dart:convert';
import 'dart:typed_data';

import 'package:darniya/data/http_api.dart';
import 'package:darniya/data/models.dart';
import 'package:darniya/data/token_store.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class MemoryStore implements TokenStore {
  StoredSession? session = const StoredSession(access: 'a1', refresh: 'r1', userId: 'moi');
  @override
  Future<StoredSession?> read() async => session;
  @override
  Future<void> write(StoredSession? value) async => session = value;
}

/// Serveur simulé : le jeton `a1` est expiré, `r1` se renouvelle une seule fois.
class FakeServer implements HttpClientAdapter {
  int refreshCalls = 0;
  bool refuseRefresh = false, offline = false;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? stream, Future<void>? cancel) async {
    await Future<void>.delayed(const Duration(milliseconds: 5));
    ResponseBody reply(int status, Object body) => ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        'content-type': ['application/json'],
      }, //
    );
    if (options.path == '/auth/refresh') {
      refreshCalls++;
      if (offline) throw DioException.connectionError(requestOptions: options, reason: 'hors ligne');
      if (refuseRefresh || refreshCalls > 1) return reply(401, {'code': 'session_expired'});
      return reply(200, {'accessToken': 'a2', 'refreshToken': 'r2', 'userId': 'moi'});
    }
    return options.headers['Authorization'] == 'Bearer a2' ? reply(200, []) : reply(401, {'code': 'unauthorized'});
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late MemoryStore store;
  late FakeServer server;
  late HttpApi api;

  setUp(() async {
    store = MemoryStore();
    server = FakeServer();
    api = HttpApi('http://test.invalid', store, adapter: server);
    await api.restoreSession();
  });

  test('des appels simultanés partagent un seul renouvellement', () async {
    await Future.wait([api.conversations(), api.conversations(), api.discover(const DiscoverFilter())]);
    expect(server.refreshCalls, 1);
    expect(store.session!.refresh, 'r2');
  });

  test('un renouvellement refusé ferme la session', () async {
    server.refuseRefresh = true;
    final expired = expectLater(api.sessionExpired, emits(null));
    await expectLater(api.conversations(), throwsA(isA<ApiError>()));
    await expired;
    expect(store.session, isNull);
  });

  test('une coupure réseau pendant le renouvellement garde la session', () async {
    server.offline = true;
    await expectLater(api.conversations(), throwsA(ApiError.network));
    expect(store.session!.refresh, 'r1');
  });
}
