import 'package:darniya/data/http_api.dart';
import 'package:darniya/data/models.dart';
import 'package:darniya/data/token_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

/// Le vrai client contre le vrai serveur. Voir README, « Tests ».
const url = String.fromEnvironment('API_URL', defaultValue: 'http://localhost:8080');

class MemoryStore implements TokenStore {
  StoredSession? session;
  @override
  Future<StoredSession?> read() async => session;
  @override
  Future<void> write(StoredSession? value) async => session = value;
}

void main() {
  test('inscription, accord mutuel, message en temps réel, lecture, suppression', () async {
    const password = 'motdepasse-e2e';
    final run = const Uuid().v4().substring(0, 8);
    MyProfile profile(String name, String gender) => MyProfile(
      firstName: name,
      lastName: 'E2E',
      gender: gender,
      birthDate: DateTime(1995, 5, 20),
      city: 'Ville-$run', //
      maritalStatus: 'single',
      horizon: 'one_year',
      children: 'yes',
      priorities: const ['family'],
    );
    final sara = HttpApi(url, MemoryStore()), omar = HttpApi(url, MemoryStore());
    final saraId = await sara.register('sara-$run@test.invalid', password, profile('Sara', 'female'));
    await omar.register('omar-$run@test.invalid', password, profile('Omar', 'male'));

    final found = await omar.discover(DiscoverFilter(city: 'Ville-$run'));
    expect(found.single.profile.id, saraId);
    expect(found.single.profile.lastName, isNull);

    final events = <LiveEvent>[];
    final live = sara.live().listen(events.add);
    Future<LiveEvent> event(String type) async {
      for (var i = 0; i < 50; i++) {
        for (final e in events) {
          if (e.type == type) return e;
        }
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      fail('Évènement $type non reçu');
    }

    await event('ready');
    await omar.sendInterest(saraId, 'Bonjour');
    await event('interest');
    final chat = await sara.answerInterest((await sara.interests()).received.single.id, accept: true);
    final sent = await omar.sendMessage(chat!, const Uuid().v4(), 'Salam Sara');
    expect((await event('message')).message!.id, sent.id);

    await sara.markRead(chat);
    expect((await omar.messages(chat)).single.isRead, isTrue);
    expect((await omar.conversations()).single.profile.lastName, 'E2E');

    await live.cancel();
    await sara.deleteAccount(password);
    expect(await omar.conversations(), isEmpty);
    await omar.deleteAccount(password);
  });
}
