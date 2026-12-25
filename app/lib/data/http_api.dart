import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'darniya_api.dart';
import 'models.dart';
import 'token_store.dart';

class HttpApi implements DarniyaApi {
  HttpApi(this.baseUrl, this._store, {HttpClientAdapter? adapter}) {
    if (adapter != null) _dio.httpClientAdapter = adapter;
  }

  final String baseUrl;
  final TokenStore _store;
  late final _dio = Dio(
    BaseOptions(
      baseUrl: '$baseUrl/v1',
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
      // Les statuts sont traités dans _call, à un seul endroit.
      validateStatus: (_) => true,
    ),
  );
  final _expired = StreamController<void>.broadcast();
  StoredSession? _session;
  Future<void>? _refreshing;

  @override
  Stream<void> get sessionExpired => _expired.stream;

  Future<dynamic> _call(String method, String path, {Object? body, Json? query, bool auth = true}) async {
    Future<Response<dynamic>> attempt() => _request(method, path, body, query, auth ? _session?.access : null);

    final tokenUsed = _session?.access;
    var response = await attempt();
    if (auth && response.statusCode == 401) {
      // Un autre appel a peut-être déjà renouvelé le jeton pendant que celui-ci attendait.
      if (_session?.access == tokenUsed) await _refresh();
      response = await attempt();
    }
    return _unwrap(response);
  }

  Future<Response<dynamic>> _request(String method, String path, Object? body, Json? query, String? token) async {
    try {
      return await _dio.request(
        path,
        data: body,
        queryParameters: query,
        options: Options(method: method, headers: {if (token != null) 'Authorization': 'Bearer $token'}),
      );
    } on DioException {
      throw ApiError.network;
    }
  }

  dynamic _unwrap(Response<dynamic> response) {
    if (response.statusCode! < 300) return response.data;
    final data = response.data;
    throw ApiError(data is Map && data['code'] is String ? data['code'] : 'generic');
  }

  /// Un jeton de renouvellement ne sert qu'une fois : les appels simultanés partagent le même renouvellement,
  /// sinon le serveur croirait à un vol et fermerait la session.
  Future<void> _refresh() => _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);

  Future<void> _doRefresh() async {
    final session = _session;
    if (session == null) throw const ApiError('session_expired');
    final response = await _request('POST', '/auth/refresh', {'refreshToken': session.refresh}, null, null);
    if (response.statusCode == 401) {
      // Seul un refus du serveur déconnecte. Une coupure réseau garde la session.
      await _save(null);
      _expired.add(null);
      throw const ApiError('session_expired');
    }
    await _save(_parse(_unwrap(response)));
  }

  StoredSession _parse(dynamic j) =>
      StoredSession(access: j['accessToken'], refresh: j['refreshToken'], userId: j['userId']);

  Future<String?> _save(StoredSession? session) async {
    _session = session;
    await _store.write(session);
    return session?.userId;
  }

  @override
  Future<String?> restoreSession() async => (_session = await _store.read())?.userId;

  @override
  Future<String> register(String email, String password, MyProfile profile) async {
    final body = {'email': email, 'password': password, 'profile': profile.toJson()};
    return (await _save(_parse(await _call('POST', '/auth/register', body: body, auth: false))))!;
  }

  @override
  Future<String> login(String email, String password) async {
    final body = {'email': email, 'password': password};
    return (await _save(_parse(await _call('POST', '/auth/login', body: body, auth: false))))!;
  }

  @override
  Future<void> logout() async {
    final session = _session;
    await _save(null);
    if (session == null) return;
    try {
      await _call('POST', '/auth/logout', body: {'refreshToken': session.refresh}, auth: false);
    } on ApiError {
      // Hors ligne, la déconnexion locale suffit : le jeton oublié expirera côté serveur.
    }
  }

  @override
  Future<Me> me() async => Me.fromJson(await _call('GET', '/me'));

  @override
  Future<Me> updateProfile(MyProfile profile) async => Me.fromJson(await _call('PUT', '/me', body: profile.toJson()));

  @override
  Future<String> exportData() async => const JsonEncoder.withIndent('  ').convert(await _call('GET', '/me/export'));

  @override
  Future<void> deleteAccount(String password) async {
    await _call('POST', '/me/delete', body: {'password': password});
    await _save(null);
  }

  @override
  Future<List<Suggestion>> discover(DiscoverFilter f) async {
    final query = {'minAge': f.minAge, 'maxAge': f.maxAge, if (f.city != null) 'city': f.city};
    return [for (final s in await _call('GET', '/discover', query: query)) Suggestion.fromJson(s)];
  }

  @override
  Future<Interests> interests() async => Interests.fromJson(await _call('GET', '/interests'));

  @override
  Future<void> sendInterest(String userId, String note) =>
      _call('POST', '/interests', body: {'toUserId': userId, 'note': note});

  @override
  Future<String?> answerInterest(String interestId, {required bool accept}) async =>
      (await _call('POST', '/interests/$interestId/${accept ? 'accept' : 'decline'}'))['conversationId'];

  @override
  Future<List<Conversation>> conversations() async => [
    for (final c in await _call('GET', '/conversations')) Conversation.fromJson(c),
  ];

  @override
  Future<List<Message>> messages(String conversationId, {int? before}) async => [
    for (final m in await _call('GET', '/conversations/$conversationId/messages', query: {'before': ?before}))
      Message.fromJson(m),
  ];

  @override
  Future<Message> sendMessage(String conversationId, String clientId, String body) async => Message.fromJson(
    await _call('POST', '/conversations/$conversationId/messages', body: {'clientId': clientId, 'body': body}),
  );

  @override
  Future<void> markRead(String conversationId) => _call('POST', '/conversations/$conversationId/read');

  @override
  Future<void> block(String userId) => _call('POST', '/blocks', body: {'userId': userId});

  @override
  Future<void> report(String userId, String reason) =>
      _call('POST', '/reports', body: {'userId': userId, 'reason': reason});

  /// Connexion temps réel qui se rétablit seule, avec une attente croissante entre deux essais.
  /// `ready` signale chaque (re)connexion : les écrans rechargent alors ce qu'ils ont pu manquer.
  @override
  Stream<LiveEvent> live() {
    WebSocketChannel? channel;
    var active = true;
    late final StreamController<LiveEvent> controller;

    Future<void> run() async {
      var failures = 0;
      while (active && _session != null) {
        try {
          channel = WebSocketChannel.connect(Uri.parse('${baseUrl.replaceFirst('http', 'ws')}/v1/live'));
          await channel!.ready;
          if (!active) break;
          channel!.sink.add(_session!.access);
          await for (final raw in channel!.stream) {
            failures = 0;
            controller.add(LiveEvent.fromJson(jsonDecode(raw)));
          }
          if (channel!.closeCode == 1008) await _refresh();
        } catch (_) {
          // Serveur injoignable ou coupure : on réessaie plus bas.
        }
        if (!active) break;
        await Future<void>.delayed(Duration(seconds: min(30, 1 << min(failures++, 5))));
      }
    }

    controller = StreamController<LiveEvent>(
      onListen: run,
      onCancel: () {
        active = false;
        channel?.sink.close();
      },
    );
    return controller.stream;
  }
}
