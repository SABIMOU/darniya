import 'models.dart';

/// Contrat entre les écrans et les données. Deux implémentations : [HttpApi] pour le vrai serveur
/// et [DemoApi], en mémoire, pour présenter l'application sans serveur ni réseau.
abstract interface class DarniyaApi {
  /// Identifiant de la personne connectée, ou `null` si aucune session n'est enregistrée.
  Future<String?> restoreSession();
  Future<String> register(String email, String password, MyProfile profile);
  Future<String> login(String email, String password);
  Future<void> logout();

  /// Émet quand le serveur refuse définitivement la session.
  Stream<void> get sessionExpired;

  Future<Me> me();
  Future<Me> updateProfile(MyProfile profile);
  Future<String> exportData();
  Future<void> deleteAccount(String password);

  Future<List<Suggestion>> discover(DiscoverFilter filter);
  Future<Interests> interests();
  Future<void> sendInterest(String userId, String note);

  /// Renvoie l'identifiant de la conversation ouverte si la demande est acceptée.
  Future<String?> answerInterest(String interestId, {required bool accept});

  Future<List<Conversation>> conversations();

  /// Messages du plus récent au plus ancien, antérieurs à [before] s'il est donné.
  Future<List<Message>> messages(String conversationId, {int? before});
  Future<Message> sendMessage(String conversationId, String clientId, String body);
  Future<void> markRead(String conversationId);

  Future<void> block(String userId);
  Future<void> report(String userId, String reason);

  Stream<LiveEvent> live();
}
