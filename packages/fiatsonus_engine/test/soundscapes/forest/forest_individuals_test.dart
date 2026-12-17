import 'dart:math' as math;

import 'package:fiatsonus_engine/src/soundscapes/forest/forest_individuals.dart';
import 'package:fiatsonus_engine/src/soundscapes/forest/forest_recipe.dart';
import 'package:test/test.dart';

typedef R = ForestRecipe;

final _seeds = [for (var s = 1; s <= 50; s++) s];

/// Index of [x]'s stratum when `lo..hi` is split in [n] equal parts.
int _linearStratum(double x, double lo, double hi, int n) =>
    ((x - lo) / (hi - lo) * n).floor();

void main() {
  test('12 crickets and 4 katydids, every trait inside its range', () {
    for (final seed in _seeds) {
      final f = ForestIndividuals(seed);
      expect(f.crickets.length, 12);
      expect(f.katydids.length, 4);
      for (final c in f.crickets) {
        final why = 'seed $seed';
        expect(c.pan, inInclusiveRange(-R.panWidth, R.panWidth), reason: why);
        expect(c.metres, inInclusiveRange(2, 20), reason: why);
        expect(c.hz, inInclusiveRange(3500, 5500), reason: why);
        expect(c.chirpsPerSecond, inInclusiveRange(1, 3), reason: why);
        expect(c.pulses, inInclusiveRange(3, 6), reason: why);
        expect(c.pulseSeconds, inInclusiveRange(0.010, 0.025), reason: why);
      }
      for (final k in f.katydids) {
        final why = 'seed $seed';
        expect(k.pan, inInclusiveRange(-R.panWidth, R.panWidth), reason: why);
        expect(k.metres, inInclusiveRange(2, 20), reason: why);
        expect(k.hz, inInclusiveRange(6000, 9000), reason: why);
        expect(k.q, inInclusiveRange(3, 6), reason: why);
        expect(k.pulseHz, inInclusiveRange(30, 80), reason: why);
      }
    }
  });

  test('same seed gives the same traits; seeds 1 and 2 differ', () {
    final a = ForestIndividuals(7);
    final b = ForestIndividuals(7);
    for (var i = 0; i < 12; i++) {
      final x = a.crickets[i], y = b.crickets[i];
      expect(
        [x.pan, x.metres, x.hz, x.chirpsPerSecond, x.pulseSeconds, x.gain],
        [y.pan, y.metres, y.hz, y.chirpsPerSecond, y.pulseSeconds, y.gain],
      );
      expect(x.pulses, y.pulses);
    }
    for (var j = 0; j < 4; j++) {
      final x = a.katydids[j], y = b.katydids[j];
      expect(
        [x.pan, x.metres, x.hz, x.q, x.pulseHz, x.gain],
        [y.pan, y.metres, y.hz, y.q, y.pulseHz, y.gain],
      );
    }
    final one = ForestIndividuals(1).crickets[0];
    final two = ForestIndividuals(2).crickets[0];
    expect(one.pan, isNot(two.pan));
    expect(one.hz, isNot(two.hz));
  });

  test('every prefix of crickets spreads across the stereo field', () {
    for (final seed in _seeds) {
      final f = ForestIndividuals(seed);
      for (var prefix = 3; prefix <= 12; prefix++) {
        final pans = [
          -R.panWidth,
          R.panWidth,
          for (var i = 0; i < prefix; i++) f.crickets[i].pan,
        ]..sort();
        var gap = 0.0;
        for (var i = 1; i < pans.length; i++) {
          gap = math.max(gap, pans[i] - pans[i - 1]);
        }
        expect(
          gap,
          lessThanOrEqualTo(math.max(0.3, 3.6 / prefix) + 0.08),
          reason: 'seed $seed prefix $prefix',
        );
      }
    }
  });

  test('no two crickets share a pan stratum or a pitch stratum', () {
    for (final seed in _seeds) {
      final f = ForestIndividuals(seed);
      final pans = {
        for (final c in f.crickets)
          _linearStratum(c.pan, -R.panWidth, R.panWidth, 12),
      };
      final pitches = {
        for (final c in f.crickets)
          (math.log(c.hz / 3500) / math.log(5500 / 3500) * 12).floor(),
      };
      expect(pans.length, 12, reason: 'seed $seed');
      expect(pitches.length, 12, reason: 'seed $seed');
    }
  });

  test('distance and tempo of a slot stay close across seeds', () {
    final all = [for (final s in _seeds) ForestIndividuals(s)];
    for (var i = 0; i < 12; i++) {
      final metres = [for (final f in all) f.crickets[i].metres];
      final tempo = [for (final f in all) f.crickets[i].chirpsPerSecond];
      expect(
        metres.reduce(math.max) / metres.reduce(math.min),
        lessThanOrEqualTo(math.pow(10, 1 / 12)),
        reason: 'slot $i metres',
      );
      expect(
        tempo.reduce(math.max) / tempo.reduce(math.min),
        lessThanOrEqualTo(math.pow(3, 1 / 12)),
        reason: 'slot $i tempo',
      );
    }
  });

  test('gain is spotGain; every chirp fits its limit', () {
    for (final seed in _seeds) {
      final f = ForestIndividuals(seed);
      for (final c in f.crickets) {
        expect(c.gain, R.spotGain(c.metres, c.hz));
        final seconds =
            ((c.pulses - 1) * R.pulsePeriodRatio + 1) * c.pulseSeconds;
        final limit =
            R.chirpMaxShare /
            (c.chirpsPerSecond *
                R.warmthMaxScale *
                (1 + R.driftBand) /
                (1 - R.chirpJitter));
        expect(seconds, lessThanOrEqualTo(limit * (1 + 1e-12)));
      }
      for (final k in f.katydids) {
        expect(k.gain, R.spotGain(k.metres, k.hz));
      }
    }
  });

  test('neighbours are the two other crickets nearest by pan', () {
    for (final seed in _seeds) {
      final f = ForestIndividuals(seed);
      for (var k = 0; k < 12; k++) {
        final a = f.neighbour(k, 0), b = f.neighbour(k, 1);
        expect(a, isNot(b));
        expect(a, isNot(k));
        expect(b, isNot(k));
        double d(int i) => (f.crickets[i].pan - f.crickets[k].pan).abs();
        final far = math.max(d(a), d(b));
        for (var i = 0; i < 12; i++) {
          if (i == k || i == a || i == b) continue;
          expect(d(i), greaterThanOrEqualTo(far), reason: 'seed $seed $k');
        }
      }
    }
  });
}
