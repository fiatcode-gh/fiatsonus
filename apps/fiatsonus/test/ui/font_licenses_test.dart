import 'package:fiatsonus/src/ui/font_licenses.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the Inter licence is registered with the licence page', () async {
    LicenseRegistry.reset();
    addTearDown(LicenseRegistry.reset);

    registerFontLicenses();
    final entries = await LicenseRegistry.licenses.toList();

    final inter = entries.where((e) => e.packages.contains('Inter')).toList();
    expect(inter, hasLength(1));
    final text = inter.single.paragraphs.map((p) => p.text).join('\n');
    expect(text, contains('SIL Open Font License, Version 1.1'));
  });
}
