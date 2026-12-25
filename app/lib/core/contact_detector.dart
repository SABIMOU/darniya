/// Repère un numéro, une adresse e-mail ou un lien, pour demander confirmation avant l'envoi.
/// C'est un rappel de prudence, pas un filtre : la personne garde la décision.
bool containsContact(String text) {
  // Chiffres arabes orientaux ramenés aux chiffres latins.
  final latin = text.replaceAllMapped(
    RegExp('[\u0660-\u0669]'),
    (m) => String.fromCharCode(m[0]!.codeUnitAt(0) - 0x0660 + 0x30),
  );
  return _phone.hasMatch(latin) || _email.hasMatch(latin) || _link.hasMatch(latin);
}

/// Numéro marocain (06…, 07…, 05…, +212…, 00212…) ou international avec +, séparateurs acceptés.
final _phone = RegExp(r'(?<!\d)(?:(?:\+|00)\d{1,3}(?:[ .\-]?\d){8,11}|0[5-7](?:[ .\-]?\d){8})(?!\d)');
final _email = RegExp(r'[^\s@]+@[^\s@]+\.[a-z]{2,}', caseSensitive: false);
final _link = RegExp(r'(?:https?://|www\.|wa\.me/|t\.me/)\S+', caseSensitive: false);
