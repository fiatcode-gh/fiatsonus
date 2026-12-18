import 'package:fiatsonus/src/ui/font_licenses.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the Inter and Instrument Serif licences are registered with the '
      'licence page', () async {
    LicenseRegistry.reset();
    addTearDown(LicenseRegistry.reset);

    registerFontLicenses();
    final entries = await LicenseRegistry.licenses.toList();

    for (final family in ['Inter', 'Instrument Serif']) {
      final matching = entries
          .where((e) => e.packages.contains(family))
          .toList();
      expect(matching, hasLength(1), reason: family);
      final text = matching.single.paragraphs.map((p) => p.text).join('\n');
      expect(
        text,
        contains('SIL Open Font License, Version 1.1'),
        reason: family,
      );
    }
  });
}
