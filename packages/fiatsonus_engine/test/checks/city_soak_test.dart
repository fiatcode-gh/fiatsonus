// City long run: 8 simulated hours per rate, every window metered whole and
// judged per hour (power mean of its six windows), because what passes makes
// a single window too uneven to compare. Run with `dart test -t soak`.
@Tags(['soak'])
library;

import 'package:test/test.dart';

import 'soak_checks.dart';

void main() {
  defineSoakChecks(
    const SoakConfig(
      scape: 'city',
      lufsMin: -21,
      lufsMax: -19,
      meterSeconds: 600,
      windowsPerGroup: 6,
    ),
  );
}
