import 'package:fiatsonus/src/ui/bundled_licenses.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'every bundled licence is registered once with its own notice',
    () async {
      LicenseRegistry.reset();
      addTearDown(LicenseRegistry.reset);

      registerBundledLicenses();
      final entries = await LicenseRegistry.licenses.toList();

      for (final MapEntry(key: name, value: notices) in {
        'Inter': ['SIL Open Font License, Version 1.1'],
        'Instrument Serif': ['SIL Open Font License, Version 1.1'],
        'SoLoud': ['Copyright (c) 2013-2018 Jari Komppa'],
        'Signalsmith Stretch': [
          'Copyright (c) 2022 Geraint Luff / Signalsmith Audio Ltd.',
          'The above copyright notice and this permission notice shall be '
              'included',
        ],
        'Signalsmith Linear': [
          'Copyright (c) 2025 Signalsmith Audio',
          'The above copyright notice and this permission notice shall be '
              'included',
        ],
        'PFFFT': [
          'Copyright (c) 2013  Julien Pommier',
          'Copyright (c) 2004 the University Corporation for Atmospheric '
              'Research',
          'Redistributions in binary form must reproduce the above copyright '
              'notice',
          'THIS SOFTWARE IS PROVIDED "AS IS"',
        ],
      }.entries) {
        final matching = entries
            .where((e) => e.packages.contains(name))
            .toList();
        expect(matching, hasLength(1), reason: name);
        final text = matching.single.paragraphs.map((p) => p.text).join('\n');
        for (final notice in notices) {
          expect(text, contains(notice), reason: name);
        }
      }
    },
  );
}
