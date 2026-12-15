import 'dart:math' as math;

import 'package:fiatsonus_engine/src/primitives/rng.dart';
import 'package:fiatsonus_engine/src/soundscapes/stream/stream_spots.dart';
import 'package:test/test.dart';

const _eps = 1e-12;

StreamSpots _drawn(int seed) => StreamSpots()..draw(Rng(Rng.mix(seed, 1)));

List<double> _sorted(StreamSpots s, double Function(int) get) =>
    [for (var i = 0; i < s.count; i++) get(i)]..sort();

void _expectSame(StreamSpots a, StreamSpots b) {
  expect(a.count, b.count);
  for (var i = 0; i < a.count; i++) {
    expect(a.pan(i), b.pan(i), reason: 'pan $i');
    expect(a.activity(i), b.activity(i), reason: 'activity $i');
    expect(a.distance(i), b.distance(i), reason: 'distance $i');
    expect(a.gain(i), b.gain(i), reason: 'gain $i');
    expect(a.pitch(i), b.pitch(i), reason: 'pitch $i');
  }
}

void main() {
  test('count is 0 before the first draw', () {
    expect(StreamSpots().count, 0);
  });

  test('count is 6..10, both ends occur, pans stay in -0.9..0.9', () {
    final counts = <int>{};
    for (var seed = 1; seed <= 1000; seed++) {
      final s = _drawn(seed);
      expect(s.count, inInclusiveRange(StreamSpots.minCount, 10));
      counts.add(s.count);
      for (var i = 0; i < s.count; i++) {
        expect(s.pan(i), inInclusiveRange(-0.9, 0.9), reason: 'seed $seed');
      }
    }
    expect(counts, containsAll([6, 10]));
    expect(StreamSpots.maxCount, 10);
  });

  test('pans, activities and pitches are stratified', () {
    for (var seed = 1; seed <= 1000; seed++) {
      final s = _drawn(seed);
      final n = s.count;
      final pans = _sorted(s, s.pan);
      final acts = _sorted(s, s.activity);
      final pitches = _sorted(s, s.pitch);
      for (var j = 0; j < n; j++) {
        final lo = (j + 0.25) / n;
        final hi = (j + 0.75) / n;
        expect(
          pans[j],
          inInclusiveRange(-0.9 + 1.8 * lo - _eps, -0.9 + 1.8 * hi + _eps),
          reason: 'seed $seed pan $j',
        );
        expect(
          acts[j],
          inInclusiveRange(
            0.2 * math.pow(5, lo) - _eps,
            0.2 * math.pow(5, hi) + _eps,
          ),
          reason: 'seed $seed activity $j',
        );
        expect(
          pitches[j],
          inInclusiveRange(lo - _eps, hi + _eps),
          reason: 'seed $seed pitch $j',
        );
      }
    }
  });

  test('distance and gain are coupled to activity', () {
    for (var seed = 1; seed <= 1000; seed++) {
      final s = _drawn(seed);
      final order = [for (var i = 0; i < s.count; i++) i]
        ..sort((a, b) => s.activity(a).compareTo(s.activity(b)));
      final least = order.first;
      final most = order.last;
      expect(s.distance(most), closeTo(2, _eps));
      expect(s.gain(most), closeTo(1, _eps));
      expect(s.distance(least), closeTo(6, _eps));
      expect(s.gain(least), closeTo(0.5, _eps));
      for (var k = 1; k < order.length; k++) {
        expect(
          s.distance(order[k]),
          lessThan(s.distance(order[k - 1])),
          reason: 'seed $seed',
        );
      }
      for (var i = 0; i < s.count; i++) {
        expect(s.gain(i), closeTo(math.min(1, 3 / s.distance(i)), _eps));
      }
    }
  });

  test('draws are deterministic and depend on the seed', () {
    _expectSame(_drawn(5), _drawn(5));
    final a = _drawn(1);
    final b = _drawn(2);
    final n = math.min(a.count, b.count);
    expect([
      for (var i = 0; i < n; i++) a.pan(i),
    ], isNot([for (var i = 0; i < n; i++) b.pan(i)]));
  });

  test('pick shares follow activity', () {
    for (final seed in [1, 2, 3]) {
      final s = _drawn(seed);
      final hits = List<int>.filled(s.count, 0);
      const steps = 100000;
      for (var i = 0; i < steps; i++) {
        hits[s.pick((i + 0.5) / steps)]++;
      }
      var total = 0.0;
      for (var i = 0; i < s.count; i++) {
        total += s.activity(i);
      }
      for (var i = 0; i < s.count; i++) {
        expect(
          hits[i] / steps,
          closeTo(s.activity(i) / total, 1e-4),
          reason: 'seed $seed spot $i',
        );
      }
      expect(s.pick(0), 0);
      expect(s.pick(0.9999999999), s.count - 1);
    }
  });

  test('share is activity over the total and sums to 1', () {
    for (var seed = 1; seed <= 50; seed++) {
      final s = _drawn(seed);
      var total = 0.0;
      for (var i = 0; i < s.count; i++) {
        total += s.activity(i);
      }
      var sum = 0.0;
      for (var i = 0; i < s.count; i++) {
        expect(s.share(i), closeTo(s.activity(i) / total, _eps));
        sum += s.share(i);
      }
      expect(sum, closeTo(1, _eps), reason: 'seed $seed');
    }
  });

  test('a second draw fully replaces the first', () {
    final s = _drawn(10);
    for (var seed = 11; seed <= 40; seed++) {
      s.draw(Rng(Rng.mix(seed, 1)));
      _expectSame(s, _drawn(seed));
    }
  });
}
