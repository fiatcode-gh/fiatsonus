import 'dart:math' as math;

import 'package:fiatsonus_engine/src/primitives/rng.dart';
import 'package:fiatsonus_engine/src/soundscapes/stream/pitch_run.dart';
import 'package:test/test.dart';

const _eps = 1e-12;
final _limit = math.log(1.15);

PitchRun _run() => PitchRun(_limit, 0.35);

void main() {
  test('free mode returns a uniform offset and leaves the run state', () {
    final run = _run();
    expect(run.next(0.9, 0.5, 0.9), closeTo(0.045, _eps));
    expect(run.next(0.1, 0.25, 0.0), closeTo(-_limit + 0.5 * _limit, _eps));
    expect(run.next(0.34, 1.0, 0.0), closeTo(_limit, _eps));
    expect(run.next(0.0, 0.0, 0.0), closeTo(-_limit, _eps));
    expect(run.next(0.9, 0.0, 0.9), closeTo(0.065, _eps));
  });

  test('a run step moves by 0.02 to 0.07 in the current direction', () {
    expect(_run().next(0.35, 0.0, 0.9), closeTo(0.02, _eps));
    expect(_run().next(0.35, 1.0, 0.9), closeTo(0.07, _eps));
    final run = _run()..next(0.9, 0.0, 0.1);
    expect(run.next(0.9, 0.6, 0.9), closeTo(-0.02 - 0.05, _eps));
  });

  test('flipR under 0.15 reverses the direction', () {
    expect(_run().next(0.9, 0.0, 0.1499), closeTo(-0.02, _eps));
    expect(_run().next(0.9, 0.0, 0.15), closeTo(0.02, _eps));
  });

  test('hitting a limit clamps and reverses', () {
    final up = _run();
    expect(up.next(0.9, 1.0, 0.9), closeTo(0.07, _eps));
    expect(up.next(0.9, 1.0, 0.9), closeTo(_limit, _eps));
    expect(up.next(0.9, 1.0, 0.9), closeTo(_limit - 0.07, _eps));

    final down = _run()..next(0.9, 1.0, 0.0);
    expect(down.next(0.9, 1.0, 0.9), closeTo(-_limit, _eps));
    expect(down.next(0.9, 1.0, 0.9), closeTo(-_limit + 0.07, _eps));
  });

  test('10,000 random calls stay within the limit and reach both ends', () {
    final rng = Rng(3);
    final run = _run();
    var lo = 0.0;
    var hi = 0.0;
    for (var i = 0; i < 10000; i++) {
      final x = run.next(rng.nextDouble(), rng.nextDouble(), rng.nextDouble());
      expect(x, inInclusiveRange(-_limit, _limit));
      lo = math.min(lo, x);
      hi = math.max(hi, x);
    }
    expect(lo, lessThan(-0.95 * _limit));
    expect(hi, greaterThan(0.95 * _limit));
  });
}
