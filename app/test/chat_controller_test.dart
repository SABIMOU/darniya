import 'package:darniya/core/providers.dart';
import 'package:darniya/data/demo_api.dart';
import 'package:darniya/data/models.dart';
import 'package:darniya/features/chat_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Coupe le réseau à la demande, parfois après que le serveur a déjà reçu le message.
class FlakyApi extends DemoApi {
  FlakyApi() : super(delay: Duration.zero, replyDelay: const Duration(milliseconds: 20));
  bool offline = false;
  final clientIds = <String>[];

  @override
  Future<Message> sendMessage(String conversationId, String clientId, String body) {
    clientIds.add(clientId);
    if (offline) throw ApiError.network;
    return super.sendMessage(conversationId, clientId, body);
  }
}

void main() {
  late FlakyApi api;
  late ProviderContainer container;
  final chat = chatProvider('chat-kenza');

  setUp(() async {
    api = FlakyApi();
    container = ProviderContainer.test(retry: (_, _) => null, overrides: [apiProvider.overrideWithValue(api)]);
    await container.read(sessionProvider.future);
    await container.read(sessionProvider.notifier).login('', '');
    container.listen(chat, (_, _) {});
    await pumpEventQueue();
  });

  test('un envoi raté reste visible puis repart avec le même identifiant', () async {
    final before = container.read(chat).messages.length;
    api.offline = true;
    await container.read(chat.notifier).send('Bonjour');
    final failed = container.read(chat).outgoing.single;
    expect(failed.failed, isTrue);

    api.offline = false;
    await container.read(chat.notifier).retry(failed);
    expect(container.read(chat).outgoing, isEmpty);
    expect(container.read(chat).messages, hasLength(before + 1));
    expect(api.clientIds.toSet(), hasLength(1));
  });

  test('la réponse arrive en temps réel et marque mes messages comme lus', () async {
    await container.read(chat.notifier).send('Bonjour');
    await Future<void>.delayed(const Duration(milliseconds: 60));
    final messages = container.read(chat).messages;
    expect(messages.first.senderId, 'kenza');
    expect(messages[1].isRead, isTrue);
    expect(messages.map((m) => m.id).toSet(), hasLength(messages.length));
  });

  test('ouvrir la conversation remet le compteur de non lus à zéro', () async {
    final conversations = await container.read(conversationsProvider.future);
    expect(conversations.single.unread, 0);
  });
}
