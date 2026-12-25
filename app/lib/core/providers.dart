import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/darniya_api.dart';
import '../data/demo_api.dart';
import '../data/http_api.dart';
import '../data/models.dart';
import '../data/token_store.dart';

/// `--dart-define=API_URL=…` branche l'application sur un serveur. Sans adresse, elle est en démonstration.
const apiUrl = String.fromEnvironment('API_URL');
const isDemo = apiUrl == '';

final apiProvider = Provider<DarniyaApi>((ref) => isDemo ? DemoApi() : HttpApi(apiUrl, SecureTokenStore()));

/// Identifiant de la personne connectée, `null` si déconnectée, en chargement au démarrage.
final sessionProvider = AsyncNotifierProvider<SessionNotifier, String?>(SessionNotifier.new);

class SessionNotifier extends AsyncNotifier<String?> {
  DarniyaApi get _api => ref.read(apiProvider);

  @override
  Future<String?> build() {
    final expired = _api.sessionExpired.listen((_) => state = const AsyncData(null));
    ref.onDispose(expired.cancel);
    return _api.restoreSession();
  }

  Future<void> login(String email, String password) async => state = AsyncData(await _api.login(email, password));

  Future<void> register(String email, String password, MyProfile profile) async =>
      state = AsyncData(await _api.register(email, password, profile));

  Future<void> logout() async {
    await _api.logout();
    state = const AsyncData(null);
  }

  Future<void> deleteAccount(String password) async {
    await _api.deleteAccount(password);
    state = const AsyncData(null);
  }
}

/// Les données ci-dessous dépendent de la session : changer de compte les efface toutes.
String? _session(Ref ref) => ref.watch(sessionProvider.select((s) => s.value));

final liveProvider = StreamProvider<LiveEvent>((ref) {
  if (_session(ref) == null) return const Stream.empty();
  return ref.watch(apiProvider).live();
});

final meProvider = FutureProvider<Me>((ref) {
  _session(ref);
  return ref.watch(apiProvider).me();
});

final filterProvider = NotifierProvider<FilterNotifier, DiscoverFilter>(FilterNotifier.new);

class FilterNotifier extends Notifier<DiscoverFilter> {
  @override
  DiscoverFilter build() {
    _session(ref);
    return const DiscoverFilter();
  }

  void set(DiscoverFilter filter) => state = filter;
}

final discoverProvider = FutureProvider<List<Suggestion>>((ref) {
  _session(ref);
  return ref.watch(apiProvider).discover(ref.watch(filterProvider));
});

/// Recharge un fournisseur quand un des évènements temps réel donnés arrive.
void _reloadOn(Ref ref, Set<String> types) => ref.listen(liveProvider, (_, event) {
  if (types.contains(event.value?.type)) ref.invalidateSelf();
});

final interestsProvider = FutureProvider<Interests>((ref) {
  _session(ref);
  _reloadOn(ref, {'ready', 'interest', 'match'});
  return ref.watch(apiProvider).interests();
});

final conversationsProvider = FutureProvider<List<Conversation>>((ref) {
  _session(ref);
  _reloadOn(ref, {'ready', 'message', 'match'});
  return ref.watch(apiProvider).conversations();
});

final localeProvider = NotifierProvider<LocaleNotifier, String?>(LocaleNotifier.new);

/// Langue choisie, ou `null` pour suivre celle du téléphone.
class LocaleNotifier extends Notifier<String?> {
  @override
  String? build() => null;
  void set(String code) => state = code;
}
