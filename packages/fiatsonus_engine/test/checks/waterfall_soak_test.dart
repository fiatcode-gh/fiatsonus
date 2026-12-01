// Waterfall long run: 8 simulated hours per rate, each 600 s window metered
// over its first minute. Run with `dart test -t soak`.
@Tags(['soak'])
library;

import 'package:test/test.dart';

import 'soak_checks.dart';

void main() {
  defineSoakChecks(
    const SoakConfig(
      scape: 'waterfall',
      lufsMin: -21,
      lufsMax: -19,
      meterSeconds: 60,
      windowsPerGroup: 1,
    ),
  );
}
