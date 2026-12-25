import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['El Messiri'], await rootBundle.loadString('assets/fonts/OFL-ElMessiri.txt'));
    yield LicenseEntryWithLineBreaks(['Readex Pro'], await rootBundle.loadString('assets/fonts/OFL-ReadexPro.txt'));
  });
  // Les écrans proposent eux-mêmes « Réessayer » : pas de relance automatique en arrière-plan.
  runApp(ProviderScope(retry: (_, _) => null, child: const DarNiyaApp()));
}
