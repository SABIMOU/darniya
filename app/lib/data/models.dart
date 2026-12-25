typedef Json = Map<String, dynamic>;

/// Erreur renvoyée par l'API. [code] sert à choisir le texte affiché dans la langue de l'utilisateur.
class ApiError implements Exception {
  const ApiError(this.code);
  static const network = ApiError('network');
  final String code;

  @override
  String toString() => 'ApiError($code)';
}

const horizons = ['six_months', 'one_year', 'two_years'];
const childrenWishes = ['yes', 'no', 'open'];
const maritalStatuses = ['single', 'divorced', 'widowed'];
const allPriorities = [
  'family', 'education', 'stability', 'generosity', 'communication', 'ambition', 'simplicity', 'travel', //
];
const reportReasons = ['fake', 'disrespect', 'money', 'other'];

/// Mon propre profil, modifiable.
class MyProfile {
  const MyProfile({
    required this.firstName,
    required this.lastName,
    required this.gender,
    required this.birthDate,
    required this.city,
    required this.maritalStatus,
    required this.horizon,
    required this.children,
    this.profession = '',
    this.bio = '',
    this.canRelocate = false,
    this.priorities = const [],
    this.visible = true,
  });

  MyProfile.fromJson(Json j)
    : firstName = j['firstName'],
      lastName = j['lastName'],
      gender = j['gender'],
      birthDate = DateTime.parse(j['birthDate']),
      city = j['city'],
      maritalStatus = j['maritalStatus'],
      horizon = j['horizon'],
      children = j['children'],
      profession = j['profession'] ?? '',
      bio = j['bio'] ?? '',
      canRelocate = j['canRelocate'] ?? false,
      priorities = List<String>.from(j['priorities'] ?? const []),
      visible = j['visible'] ?? true;

  final String firstName, lastName, gender, city, maritalStatus, horizon, children, profession, bio;
  final DateTime birthDate;
  final bool canRelocate, visible;
  final List<String> priorities;

  Json toJson() => {
    'firstName': firstName,
    'lastName': lastName,
    'gender': gender,
    'birthDate': birthDate.toIso8601String().substring(0, 10),
    'city': city,
    'maritalStatus': maritalStatus,
    'horizon': horizon,
    'children': children,
    'profession': profession,
    'bio': bio,
    'canRelocate': canRelocate,
    'priorities': priorities,
    'visible': visible,
  };
}

class Me {
  const Me({required this.id, required this.email, required this.profile});
  Me.fromJson(Json j) : id = j['id'], email = j['email'], profile = MyProfile.fromJson(j['profile']);
  final String id, email;
  final MyProfile profile;
}

/// Profil d'une autre personne. [lastName] n'est fourni par l'API qu'après un accord mutuel.
class PublicProfile {
  const PublicProfile({
    required this.id,
    required this.firstName,
    required this.age,
    required this.city,
    required this.maritalStatus,
    required this.profession,
    required this.bio,
    required this.horizon,
    required this.children,
    required this.canRelocate,
    required this.priorities,
    this.lastName,
    this.isDemo = false,
  });

  PublicProfile.fromJson(Json j)
    : id = j['id'],
      firstName = j['firstName'],
      lastName = j['lastName'],
      age = j['age'],
      city = j['city'],
      maritalStatus = j['maritalStatus'],
      profession = j['profession'],
      bio = j['bio'],
      horizon = j['horizon'],
      children = j['children'],
      canRelocate = j['canRelocate'],
      priorities = List<String>.from(j['priorities']),
      isDemo = j['isDemo'];

  final String id, firstName, city, maritalStatus, profession, bio, horizon, children;
  final String? lastName;
  final int age;
  final bool canRelocate, isDemo;
  final List<String> priorities;

  String get displayName => lastName == null ? firstName : '$firstName $lastName';
}

class Suggestion {
  const Suggestion({required this.profile, required this.score, required this.reasons});
  Suggestion.fromJson(Json j)
    : profile = PublicProfile.fromJson(j['profile']),
      score = j['compatibility']['score'],
      reasons = List<String>.from(j['compatibility']['reasons']);
  final PublicProfile profile;
  final int score;
  final List<String> reasons;
}

class Interest {
  const Interest({required this.id, required this.profile, required this.note, required this.status});
  Interest.fromJson(Json j)
    : id = j['id'],
      profile = PublicProfile.fromJson(j['profile']),
      note = j['note'],
      status = j['status'];
  final String id, note, status;
  final PublicProfile profile;
}

class Interests {
  const Interests({this.received = const [], this.sent = const []});
  Interests.fromJson(Json j)
    : received = [for (final i in j['received']) Interest.fromJson(i)],
      sent = [for (final i in j['sent']) Interest.fromJson(i)];
  final List<Interest> received, sent;
}

class Message {
  const Message({
    required this.id,
    required this.conversationId,
    required this.clientId,
    required this.senderId,
    required this.body,
    required this.createdAt,
    this.isRead = false,
  });
  Message.fromJson(Json j)
    : id = j['id'],
      conversationId = j['conversationId'],
      clientId = j['clientId'],
      senderId = j['senderId'],
      body = j['body'],
      createdAt = DateTime.parse(j['createdAt']).toLocal(),
      isRead = j['readAt'] != null;
  final int id;
  final String conversationId, clientId, senderId, body;
  final DateTime createdAt;
  final bool isRead;

  Message asRead() => Message(
    id: id,
    conversationId: conversationId,
    clientId: clientId,
    senderId: senderId, //
    body: body,
    createdAt: createdAt,
    isRead: true,
  );
}

class Conversation {
  const Conversation({required this.id, required this.profile, required this.unread, this.lastMessage});
  Conversation.fromJson(Json j)
    : id = j['id'],
      profile = PublicProfile.fromJson(j['profile']),
      unread = j['unread'],
      lastMessage = j['lastMessage'] == null ? null : Message.fromJson(j['lastMessage']);
  final String id;
  final PublicProfile profile;
  final int unread;
  final Message? lastMessage;
}

/// Évènement temps réel : `ready`, `message`, `read`, `interest` ou `match`.
class LiveEvent {
  const LiveEvent(this.type, {this.message, this.conversationId});
  LiveEvent.fromJson(Json j)
    : type = j['type'],
      message = j['message'] == null ? null : Message.fromJson(j['message']),
      conversationId = j['conversationId'];
  final String type;
  final Message? message;
  final String? conversationId;
}

class DiscoverFilter {
  const DiscoverFilter({this.minAge = 18, this.maxAge = 60, this.city});
  final int minAge, maxAge;
  final String? city;
}
