import 'dart:async';
import 'dart:convert';

import 'darniya_api.dart';
import 'models.dart';

/// Démonstration autonome. Tout est fictif et reste en mémoire : rien n'est envoyé ni enregistré.
class DemoApi implements DarniyaApi {
  DemoApi({this.delay = const Duration(milliseconds: 250), this.replyDelay = const Duration(seconds: 2)}) {
    _populate();
  }

  final Duration delay, replyDelay;
  static const _myId = 'me';
  final _live = StreamController<LiveEvent>.broadcast();
  final _received = <Interest>[];
  final _sent = <Interest>[];
  final _chats = <String, PublicProfile>{};
  final _messages = <String, List<Message>>{};
  final _hidden = <String>{};
  var _nextId = 1;
  var _me = Me(
    id: _myId,
    email: 'demo@demo.invalid',
    profile: MyProfile(
      firstName: 'Ilyas',
      lastName: 'Exemple',
      gender: 'male',
      birthDate: DateTime(DateTime.now().year - 31, 1, 12),
      city: 'Casablanca',
      maritalStatus: 'single',
      horizon: 'one_year',
      children: 'yes',
      profession: 'Ingénieur',
      bio: 'Profil fictif de démonstration.',
      priorities: const ['family', 'communication', 'stability'],
    ),
  );

  /// Une demande à traiter et une conversation commencée, pour que chaque écran ait quelque chose à montrer.
  void _populate() {
    _received.clear();
    _sent.clear();
    _chats.clear();
    _messages.clear();
    _hidden.clear();
    final people = _peopleFor(_me.profile.gender);
    _received.add(
      Interest(
        id: 'request-${people[2].id}',
        profile: people[2],
        note: 'Bonjour, votre façon de parler de la famille m’a donné envie d’échanger avec vous.',
        status: 'pending',
      ),
    );
    final chat = _open(people[3]);
    _receive(chat, 'Bonjour, merci d’avoir accepté ma demande.');
    _receive(
      chat,
      'Je préfère être clair tout de suite : la famille passe avant tout. Et vous, qu’attendez-vous ?'.replaceFirst(
        'clair ',
        _me.profile.gender == 'male' ? 'claire ' : 'clair ',
      ),
    );
  }

  static PublicProfile _person(
    String name,
    int age,
    String city,
    String marital,
    String job,
    String bio,
    String horizon,
    String children, //
    bool relocate,
    List<String> priorities, [
    String? lastName,
  ]) => PublicProfile(
    id: name.toLowerCase(),
    firstName: name,
    lastName: lastName,
    age: age,
    city: city,
    maritalStatus: marital, //
    profession: job,
    bio: bio,
    horizon: horizon,
    children: children,
    canRelocate: relocate, //
    priorities: priorities,
    isDemo: true,
  );

  static List<PublicProfile> _peopleFor(String myGender) => myGender == 'male' ? _women : _men;

  static final _women = [
    _person(
      'Salma',
      28,
      'Casablanca',
      'single',
      'Architecte d’intérieur',
      'J’aime les vieilles maisons, les longues tablées du vendredi et les gens qui tiennent parole.',
      'one_year',
      'yes',
      false,
      ['family', 'communication', 'simplicity'],
    ),
    _person(
      'Imane',
      31,
      'Rabat',
      'single',
      'Professeure de physique',
      'Curieuse et calme. Je cherche quelqu’un avec qui discuter vraiment, même quand on n’est pas d’accord.',
      'one_year',
      'open',
      true,
      ['education', 'communication', 'travel'],
    ),
    _person(
      'Hajar',
      26,
      'Marrakech',
      'single',
      'Pharmacienne',
      'Randonnée dans l’Atlas dès que possible. La famille compte beaucoup pour moi.',
      'two_years',
      'yes',
      true,
      ['family', 'ambition', 'generosity'],
    ),
    _person(
      'Kenza',
      34,
      'Casablanca',
      'divorced',
      'Responsable logistique',
      'Maman d’une fille de six ans. Je préfère les choses claires dès le début.',
      'six_months',
      'open',
      false,
      ['stability', 'family', 'communication'],
    ),
  ];

  static final _men = [
    _person(
      'Adam',
      32,
      'Casablanca',
      'single',
      'Ingénieur en énergie',
      'Je cuisine mieux le tajine que je ne chante. Je veux construire un foyer serein.',
      'one_year',
      'yes',
      false,
      ['family', 'stability', 'communication'],
    ),
    _person(
      'Nabil',
      30,
      'Rabat',
      'single',
      'Traducteur',
      'Lecteur du matin, marcheur du soir. J’écoute plus que je ne parle.',
      'one_year',
      'open',
      true,
      ['communication', 'education', 'travel'],
    ),
    _person(
      'Yassir',
      29,
      'Fès',
      'single',
      'Artisan ébéniste',
      'J’ai repris l’atelier de mon grand-père. Patient, un peu têtu, toujours ponctuel.',
      'two_years',
      'yes',
      true,
      ['simplicity', 'family', 'generosity'],
    ),
    _person(
      'Reda',
      36,
      'Tanger',
      'widowed',
      'Médecin généraliste',
      'J’avance doucement et sincèrement. La mer, les livres et les conversations sans téléphone.',
      'one_year',
      'open',
      true,
      ['education', 'communication', 'stability'],
    ),
  ];

  /// Reprend les règles de `Matching` (api/…/Rules.kt), qui font référence.
  static Suggestion _compare(MyProfile me, PublicProfile other) {
    var score = 0;
    final reasons = <String>[];
    void add(int points, String reason) {
      score += points;
      reasons.add(reason);
    }

    if (me.horizon == other.horizon) add(30, 'same_horizon');
    if (me.children == other.children) {
      add(25, 'same_children');
    } else if (me.children == 'open' || other.children == 'open') {
      add(12, 'children_open');
    }
    final shared = me.priorities.where(other.priorities.contains).length;
    if (shared > 0) add(shared * 8, 'shared_priorities');
    if (me.city.toLowerCase() == other.city.toLowerCase()) {
      add(11, 'same_city');
    } else if (me.canRelocate || other.canRelocate) {
      add(6, 'can_relocate');
    }
    final now = DateTime.now(), born = me.birthDate;
    final hadBirthday = now.month > born.month || (now.month == born.month && now.day >= born.day);
    if ((now.year - born.year - (hadBirthday ? 0 : 1) - other.age).abs() <= 5) add(10, 'close_age');
    return Suggestion(profile: other, score: score, reasons: reasons);
  }

  Future<T> _answer<T>(T Function() value) => Future.delayed(delay, value);

  static PublicProfile _named(PublicProfile p) => _person(
    p.firstName,
    p.age,
    p.city,
    p.maritalStatus,
    p.profession,
    p.bio,
    p.horizon,
    p.children, //
    p.canRelocate,
    p.priorities,
    'Exemple',
  );

  String _open(PublicProfile profile) {
    final id = 'chat-${profile.id}';
    _chats[id] = _named(profile);
    _messages[id] = [];
    return id;
  }

  Message _add(String chat, String sender, String body, String clientId) {
    final message = Message(
      id: _nextId++,
      conversationId: chat,
      clientId: clientId,
      senderId: sender,
      body: body,
      createdAt: DateTime.now(), //
    );
    _messages[chat]!.insert(0, message);
    return message;
  }

  void _receive(String chat, String body) {
    if (!_chats.containsKey(chat)) return;
    final message = _add(chat, _chats[chat]!.id, body, 'demo-$_nextId');
    _live.add(LiveEvent('message', message: message, conversationId: chat));
  }

  void _readBy(String chat, bool Function(Message) which) =>
      _messages[chat] = [for (final m in _messages[chat] ?? <Message>[]) which(m) ? m.asRead() : m];

  @override
  Future<String?> restoreSession() async => null;
  @override
  Stream<void> get sessionExpired => const Stream.empty();
  @override
  Future<String> login(String email, String password) => _answer(() => _myId);
  @override
  Future<String> register(String email, String password, MyProfile profile) => _answer(() {
    _me = Me(id: _myId, email: email, profile: profile);
    _populate();
    return _myId;
  });
  @override
  Future<void> logout() async {}
  @override
  Future<Me> me() => _answer(() => _me);
  @override
  Future<Me> updateProfile(MyProfile profile) => _answer(() => _me = Me(id: _myId, email: _me.email, profile: profile));
  @override
  Future<String> exportData() =>
      _answer(() => const JsonEncoder.withIndent('  ').convert({'email': _me.email, 'profile': _me.profile.toJson()}));
  @override
  Future<void> deleteAccount(String password) => _answer(() {});

  @override
  Future<List<Suggestion>> discover(DiscoverFilter f) => _answer(() {
    final known = {..._hidden, ..._received.map((i) => i.profile.id), ..._sent.map((i) => i.profile.id)}
      ..addAll(_chats.values.map((p) => p.id));
    return [
      for (final p in _peopleFor(_me.profile.gender))
        if (!known.contains(p.id) && p.age >= f.minAge && p.age <= f.maxAge && (f.city == null || p.city == f.city))
          _compare(_me.profile, p),
    ]..sort((a, b) => b.score - a.score);
  });

  @override
  Future<Interests> interests() => _answer(() => Interests(received: [..._received], sent: [..._sent]));

  @override
  Future<void> sendInterest(String userId, String note) => _answer(() {
    final profile = _peopleFor(_me.profile.gender).firstWhere((p) => p.id == userId);
    _sent.insert(0, Interest(id: 'sent-$userId', profile: profile, note: note, status: 'pending'));
    Timer(replyDelay, () {
      final index = _sent.indexWhere((i) => i.id == 'sent-$userId');
      if (index < 0) return;
      _sent[index] = Interest(id: 'sent-$userId', profile: _named(profile), note: note, status: 'accepted');
      final chat = _open(profile);
      _live.add(LiveEvent('match', conversationId: chat));
      _receive(chat, 'Bonjour, votre profil m’a plu. Avec plaisir pour échanger.');
    });
  });

  @override
  Future<String?> answerInterest(String interestId, {required bool accept}) => _answer(() {
    final interest = _received.firstWhere((i) => i.id == interestId, orElse: () => throw const ApiError('not_found'));
    _received.remove(interest);
    if (accept) return _open(interest.profile);
    _hidden.add(interest.profile.id);
    return null;
  });

  @override
  Future<List<Conversation>> conversations() => _answer(
    () => [
      for (final MapEntry(key: id, value: profile) in _chats.entries.toList().reversed)
        Conversation(
          id: id,
          profile: profile,
          unread: _messages[id]!.where((m) => m.senderId != _myId && !m.isRead).length,
          lastMessage: _messages[id]!.firstOrNull,
        ),
    ],
  );

  @override
  Future<List<Message>> messages(String conversationId, {int? before}) => _answer(
    () => (_messages[conversationId] ?? (throw const ApiError('not_found')))
        .where((m) => before == null || m.id < before)
        .toList(),
  );

  @override
  Future<Message> sendMessage(String conversationId, String clientId, String body) => _answer(() {
    if (!_chats.containsKey(conversationId)) throw const ApiError('not_found');
    final message = _add(conversationId, _myId, body, clientId);
    Timer(replyDelay, () {
      if (!_chats.containsKey(conversationId)) return;
      _readBy(conversationId, (m) => m.senderId == _myId);
      _live.add(LiveEvent('read', conversationId: conversationId));
      _receive(conversationId, 'Réponse automatique de la démonstration : merci pour votre message.');
    });
    return message;
  });

  @override
  Future<void> markRead(String conversationId) async => _readBy(conversationId, (m) => m.senderId != _myId);

  @override
  Future<void> block(String userId) => _answer(() {
    _hidden.add(userId);
    _received.removeWhere((i) => i.profile.id == userId);
    _sent.removeWhere((i) => i.profile.id == userId);
    _chats.removeWhere((_, p) => p.id == userId);
  });

  @override
  Future<void> report(String userId, String reason) => _answer(() {});

  @override
  Stream<LiveEvent> live() => _live.stream;
}
