import 'package:darniya/app.dart';
import 'package:darniya/core/providers.dart';
import 'package:darniya/data/demo_api.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> start(WidgetTester tester, {String locale = 'fr', double textScale = 1}) async {
    // Petit téléphone : 360 x 640 points.
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.localesTestValue = [Locale(locale)];
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [apiProvider.overrideWithValue(DemoApi(delay: Duration.zero))],
        child: const DarNiyaApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('de la découverte à la conversation après accord mutuel', (tester) async {
    await start(tester);
    await tester.tap(find.text('Essayer la démonstration'));
    await tester.pumpAndSettle();
    expect(find.text('Salma'), findsOneWidget);

    await tester.tap(find.text('Salma'));
    await tester.pumpAndSettle();
    expect(find.text('Salma Exemple'), findsNothing);
    await tester.tap(find.text('Demander à échanger'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Bonjour Salma');
    await tester.tap(find.text('Envoyer'));
    await tester.pumpAndSettle();
    expect(find.text('Demande envoyée.'), findsOneWidget);
    expect(find.text('Salma'), findsNothing);

    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Messages'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salma Exemple'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Avec plaisir pour échanger'), findsOneWidget);
  });

  testWidgets('partager un numéro demande une confirmation', (tester) async {
    await start(tester);
    await tester.tap(find.text('Essayer la démonstration'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Messages'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kenza Exemple'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Mon numéro : 06 12 34 56 78');
    await tester.tap(find.byTooltip('Envoyer'));
    await tester.pumpAndSettle();
    expect(find.text('Partager vos coordonnées\u00a0?'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    // Le texte n'est pas perdu : il reste dans le champ.
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, contains('06 12'));
  });

  testWidgets('bloquer fait disparaître la conversation', (tester) async {
    await start(tester);
    await tester.tap(find.text('Essayer la démonstration'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Messages'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kenza Exemple'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Autres actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bloquer'));
    await tester.pumpAndSettle();
    // Le premier « Bloquer » est le titre de la confirmation, le second son bouton.
    await tester.tap(find.text('Bloquer').last);
    await tester.pumpAndSettle();
    expect(find.text('Kenza Exemple'), findsNothing);
  });

  testWidgets('inscription refusée sans les champs obligatoires', (tester) async {
    await start(tester);
    await tester.tap(find.text('Créer mon compte'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'pas-une-adresse');
    await tester.enterText(find.byType(TextFormField).at(1), 'court');
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    expect(find.text('Cette adresse e-mail n’est pas valide.'), findsOneWidget);
    expect(find.textContaining('entre 10 et 128'), findsOneWidget);
  });

  // Un débordement d'affichage fait échouer ces tests.
  for (final locale in ['fr', 'ar']) {
    testWidgets('chaque onglet tient sur un petit écran avec un grand texte ($locale)', (tester) async {
      await start(tester, locale: locale, textScale: 1.3);
      await tester.ensureVisible(find.byType(FilledButton).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FilledButton).first);
      await tester.pumpAndSettle();
      expect(
        Directionality.of(tester.element(find.byType(NavigationBar))),
        locale == 'ar' ? TextDirection.rtl : TextDirection.ltr,
      );
      for (final icon in [Icons.mail_outline, Icons.chat_bubble_outline, Icons.person_outline]) {
        await tester.tap(find.byIcon(icon));
        await tester.pumpAndSettle();
      }
    });
  }
}
