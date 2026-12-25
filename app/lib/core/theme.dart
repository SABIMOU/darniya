import 'package:material_ui/material_ui.dart';

/// Couleurs de DarNiya : bleu profond des façades, safran pour ce qui rapproche.
abstract final class Palette {
  static const blue = Color(0xFF2B3A9B);
  static const night = Color(0xFF161C45);
  static const saffron = Color(0xFFF0AE2C);
  static const mist = Color(0xFFF3F5FC);
  static const line = Color(0xFFDDE1F0);
  static const slate = Color(0xFF565D80);
  static const danger = Color(0xFFB3261E);
}

const _tight = TextStyle(letterSpacing: 0);
const _noSpacing = TextTheme(
  displayLarge: _tight,
  displayMedium: _tight,
  displaySmall: _tight, //
  headlineLarge: _tight,
  headlineMedium: _tight,
  headlineSmall: _tight,
  titleLarge: _tight,
  titleMedium: _tight,
  titleSmall: _tight,
  bodyLarge: _tight,
  bodyMedium: _tight,
  bodySmall: _tight,
  labelLarge: _tight,
  labelMedium: _tight,
  labelSmall: _tight,
);

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: Palette.blue).copyWith(
    primary: Palette.blue,
    onPrimary: Colors.white,
    surface: Colors.white,
    onSurface: Palette.night,
    onSurfaceVariant: Palette.slate,
    outlineVariant: Palette.line,
    error: Palette.danger,
  );
  final raw = ThemeData(colorScheme: scheme, fontFamily: 'ReadexPro');
  // L'espacement ajouté par Material entre les lettres briserait les liaisons de l'arabe.
  final base = raw.copyWith(textTheme: raw.textTheme.merge(_noSpacing));
  // El Messiri dessine l'arabe et le latin : les titres gardent le même caractère dans les deux langues.
  TextStyle title(TextStyle? style, double size) =>
      style!.copyWith(fontFamily: 'ElMessiri', fontSize: size, fontWeight: FontWeight.w700, height: 1.25);
  final text = base.textTheme.copyWith(
    displaySmall: title(base.textTheme.displaySmall, 36),
    headlineMedium: title(base.textTheme.headlineMedium, 28),
    titleLarge: title(base.textTheme.titleLarge, 22),
    titleMedium: title(base.textTheme.titleMedium, 19),
  );
  final rounded = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  return base.copyWith(
    textTheme: text,
    scaffoldBackgroundColor: Palette.mist,
    appBarTheme: AppBarTheme(
      backgroundColor: Palette.mist,
      surfaceTintColor: Colors.transparent,
      foregroundColor: Palette.night,
      titleTextStyle: text.titleLarge!.copyWith(color: Palette.night),
      centerTitle: false,
    ),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: Colors.white),
    dialogTheme: const DialogThemeData(backgroundColor: Colors.white),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Palette.line),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: rounded,
        textStyle: base.textTheme.titleSmall!.copyWith(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: rounded,
        side: const BorderSide(color: Palette.line, width: 1.5),
        textStyle: base.textTheme.titleSmall!.copyWith(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Palette.line, width: 1.5),
      ),
      helperMaxLines: 2,
      errorMaxLines: 2,
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      indicatorColor: Color(0xFFE1E5F8),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: Palette.night),
  );
}
