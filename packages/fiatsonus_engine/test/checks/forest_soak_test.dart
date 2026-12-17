// Forest long run: 8 simulated hours per rate, every 600 s window metered
// whole and judged on its own. Run with `dart test -t soak`.
@Tags(['soak'])
library;

import 'package:test/test.dart';

import 'soak_checks.dart';

void main() {
  defineSoakChecks(
    const SoakConfig(
      scape: 'forest',
      lufsMin: -21,
      lufsMax: -19,
      meterSeconds: 600,
      windowsPerGroup: 1,
    ),
  );
}
