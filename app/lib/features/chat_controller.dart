import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../core/providers.dart';
import '../data/models.dart';

class Outgoing {
  const Outgoing(this.clientId, this.body, {this.failed = false});
  final String clientId, body;
  final bool failed;
}

class ChatState {
  const ChatState({
    this.messages = const [],
    this.outgoing = const [],
    this.hasMore = false,
    this.loading = true,
    this.error,
  });

  /// Messages confirmés par le serveur, du plus récent au plus ancien.
  final List<Message> messages;

  /// Messages en cours d'envoi ou en échec, dans l'ordre de saisie.
  final List<Outgoing> outgoing;
  final bool hasMore, loading;
  final Object? error;

  ChatState copyWith({List<Message>? messages, List<Outgoing>? outgoing, bool? hasMore}) => ChatState(
    messages: messages ?? this.messages,
    outgoing: outgoing ?? this.outgoing,
    hasMore: hasMore ?? this.hasMore,
    loading: false,
  );
}

final chatProvider = NotifierProvider.autoDispose.family<ChatController, ChatState, String>(ChatController.new);

class ChatController extends Notifier<ChatState> {
  ChatController(this.conversationId);
  final String conversationId;

  /// Taille de page de l'API : une page incomplète signale le début de la conversation.
  static const _pageSize = 50;

  @override
  ChatState build() {
    ref.watch(apiProvider);
    ref.listen(liveProvider, (_, next) {
      final event = next.value;
      if (event == null) return;
      if (event.type == 'ready') {
        load();
      } else if (event.conversationId != conversationId) {
        return;
      } else if (event.type == 'message') {
        _merge([event.message!]);
        _markRead();
      } else if (event.type == 'read') {
        state = state.copyWith(messages: [for (final m in state.messages) m.asRead()]);
      }
    });
    Future.microtask(load);
    return const ChatState();
  }

  Future<void> load() async {
    try {
      final page = await ref.read(apiProvider).messages(conversationId);
      if (!ref.mounted) return;
      final first = state.messages.isEmpty;
      _merge(page);
      if (first) state = state.copyWith(hasMore: page.length == _pageSize);
      await _markRead();
    } on ApiError catch (e) {
      // Une conversation déjà affichée reste lisible hors ligne.
      if (ref.mounted && state.messages.isEmpty) state = ChatState(loading: false, error: e);
    }
  }

  Future<void> loadOlder() async {
    final page = await ref.read(apiProvider).messages(conversationId, before: state.messages.last.id);
    if (!ref.mounted) return;
    _merge(page);
    state = state.copyWith(hasMore: page.length == _pageSize);
  }

  Future<void> send(String body) => _deliver(Outgoing(const Uuid().v4(), body.trim()));

  /// Renvoie avec le même identifiant : si le premier envoi était passé, le serveur n'en crée pas un second.
  Future<void> retry(Outgoing message) => _deliver(Outgoing(message.clientId, message.body));

  Future<void> _deliver(Outgoing message) async {
    _setOutgoing(message);
    try {
      final sent = await ref.read(apiProvider).sendMessage(conversationId, message.clientId, message.body);
      if (!ref.mounted) return;
      _merge([sent]);
      ref.invalidate(conversationsProvider);
    } on ApiError {
      if (ref.mounted) _setOutgoing(Outgoing(message.clientId, message.body, failed: true));
    }
  }

  void _setOutgoing(Outgoing message) {
    final list = [...state.outgoing];
    final index = list.indexWhere((o) => o.clientId == message.clientId);
    index < 0 ? list.add(message) : list[index] = message;
    state = state.copyWith(outgoing: list);
  }

  /// Fusion par identifiant : un message reçu à la fois en temps réel et par rechargement n'apparaît qu'une fois.
  void _merge(List<Message> incoming) {
    final byId = {for (final m in state.messages) m.id: m, for (final m in incoming) m.id: m};
    final confirmed = {for (final m in incoming) m.clientId};
    state = state.copyWith(
      messages: byId.values.toList()..sort((a, b) => b.id.compareTo(a.id)),
      outgoing: [
        for (final o in state.outgoing)
          if (!confirmed.contains(o.clientId)) o,
      ],
    );
  }

  Future<void> _markRead() async {
    try {
      await ref.read(apiProvider).markRead(conversationId);
      if (ref.mounted) ref.invalidate(conversationsProvider);
    } on ApiError {
      // Sans conséquence : la lecture sera signalée à la prochaine ouverture.
    }
  }
}
