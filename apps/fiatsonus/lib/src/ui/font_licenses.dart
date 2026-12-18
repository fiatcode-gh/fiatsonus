import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Adds the bundled Inter font's SIL OFL 1.1 to Flutter's licence page.
void registerFontLicenses() {
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const [
      'Inter',
    ], await rootBundle.loadString('assets/fonts/Inter-OFL.txt'));
  });
}
