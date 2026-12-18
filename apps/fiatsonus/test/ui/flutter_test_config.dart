import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Loads the bundled Inter cuts and Instrument Serif before the UI tests
/// run, so text is laid out with the phone's metrics instead of the test
/// font's.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final loader = FontLoader('Inter');
  for (final cut in ['Regular', 'Medium', 'SemiBold']) {
    loader.addFont(rootBundle.load('assets/fonts/Inter-$cut.ttf'));
  }
  await loader.load();
  await (FontLoader('Instrument Serif')
        ..addFont(rootBundle.load('assets/fonts/InstrumentSerif-Regular.ttf')))
      .load();
  await testMain();
}
