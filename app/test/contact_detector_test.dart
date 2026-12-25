import 'package:darniya/core/contact_detector.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final text in [
    'Appelle-moi au 0612345678',
    'mon numéro : 06 12 34 56 78',
    '+212 6 12 34 56 78',
    '00212612345678',
    'رقمي ٠٦١٢٣٤٥٦٧٨',
    'ecris a nom@exemple.ma',
    'https://exemple.ma/moi',
    'wa.me/212612345678',
  ]) {
    test('détecte « $text »', () => expect(containsContact(text), isTrue));
  }

  for (final text in [
    'Bonjour, comment allez-vous ?',
    'Je suis né en 1994 et j’ai 2 frères',
    'Rendez-vous le 12/06/2026 à 18h30',
    'Mon loyer est de 4500 dirhams',
  ]) {
    test('laisse passer « $text »', () => expect(containsContact(text), isFalse));
  }
}
