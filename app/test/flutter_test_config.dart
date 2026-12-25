import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Charge les vraies polices : les tests mesurent alors les mêmes largeurs que l'application.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final name in ['ElMessiri', 'ReadexPro']) {
    final bytes = await File('assets/fonts/$name.ttf').readAsBytes();
    await (FontLoader(name)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  }
  await testMain();
}
