import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Adds the SIL OFL 1.1 of the bundled fonts, Inter and Instrument Serif,
/// to Flutter's licence page.
void registerFontLicenses() {
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const [
      'Inter',
    ], await rootBundle.loadString('assets/fonts/Inter-OFL.txt'));
    yield LicenseEntryWithLineBreaks(const [
      'Instrument Serif',
    ], await rootBundle.loadString('assets/fonts/InstrumentSerif-OFL.txt'));
  });
}
