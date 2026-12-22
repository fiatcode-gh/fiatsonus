import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Licence texts Flutter does not collect by itself, by the name the licence
/// page lists them under: the bundled fonts, and native code compiled into
/// `flutter_soloud`'s Android library that its package licence leaves out.
/// The native texts are copies from `flutter_soloud`'s sources; see
/// `docs/decisions/about-page.md` before upgrading it.
const Map<String, String> _bundled = {
  'Inter': 'assets/fonts/Inter-OFL.txt',
  'Instrument Serif': 'assets/fonts/InstrumentSerif-OFL.txt',
  'SoLoud': 'assets/licenses/SoLoud.txt',
  'Signalsmith Stretch': 'assets/licenses/SignalsmithStretch.txt',
  'Signalsmith Linear': 'assets/licenses/SignalsmithLinear.txt',
  'PFFFT': 'assets/licenses/PFFFT.txt',
};

/// Adds the bundled licence texts to Flutter's licence page.
void registerBundledLicenses() {
  LicenseRegistry.addLicense(() async* {
    for (final MapEntry(key: name, value: asset) in _bundled.entries) {
      yield LicenseEntryWithLineBreaks([
        name,
      ], await rootBundle.loadString(asset));
    }
  });
}
