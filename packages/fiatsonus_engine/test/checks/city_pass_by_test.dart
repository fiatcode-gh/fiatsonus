// Each render is 1810 s of audio; one test renders up to one road.
@Timeout(Duration(minutes: 15))
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fiatsonus_engine/fiatsonus_engine.dart';
import 'package:test/test.dart';

import '../support/pass_by_windows.dart';
import 'soundscape_checks.dart';

/// The smallest seed in 1..20 with three roads on which every road has
/// pass-bys in both directions (W3): roads at 31.8 m −1.5°, 54.1 m 14.5°
/// and 104.2 m −21.4°.
const _threeRoads = 1;

/// The smallest seed in 1..20 with two roads on which every road has
/// pass-bys in both directions (W3): roads at 31.9 m 26.4° and
/// 112.1 m 3.5°.
const _twoRoads = 9;

const _seeds = [_threeRoads, _twoRoads];

/// Traffic 0 keeps pass-bys at least 15 s apart, longer than the longest
/// pass-by; Distance 0 has the least reverb.
const _params = {'traffic': 0.0, 'distance': 0.0};

const double _seconds = 1810;

/// The roads City draws when it is the first soundscape of a
/// `Master(seed: seed)`.
CityRoads _roadsOf(int seed) {
  final probe = CitySoundscape();
  Master(sampleRate: 48000, seed: seed).add(probe);
  return probe.roads;
}

final _roads = <int, CityRoads>{};

CityRoads _seed(int seed) => _roads.putIfAbsent(seed, () => _roadsOf(seed));

/// One road solo measured as rendered, and the same windows reversed in
/// time and summed to mono (for the negatives).
final class _Road {
  _Road(this.real, this.reversed, this.mono);

  final List<PassBy> real;
  final List<PassBy> reversed;
  final List<PassBy> mono;
}

final _runs = <(int, int, int), _Road>{};

/// The tires of [road] alone at Traffic 0, Distance 0, rendered once per
/// seed, rate and road; the audio is dropped after measuring.
_Road _road(int seed, int rate, int road) =>
    _runs.putIfAbsent((seed, rate, road), () {
      final out = renderMaster(
        CitySoundscape(solo: {CityLayer.tires}, road: road),
        rate: rate,
        seed: seed,
        seconds: _seconds,
        params: _params,
      ).out;
      final real = passBys(out, rate);
      final reversed = <PassBy>[];
      final mono = <PassBy>[];
      for (final p in real) {
        final n = p.frames;
        final back = Int16List(2 * n);
        final sum = Int16List(2 * n);
        for (var i = 0; i < n; i++) {
          final from = 2 * (p.start + i);
          final to = 2 * (n - 1 - i);
          back[to] = out[from];
          back[to + 1] = out[from + 1];
          sum[2 * i] = sum[2 * i + 1] = (out[from] + out[from + 1]) ~/ 2;
        }
        reversed.add(measure(back, rate, 0, n));
        mono.add(measure(sum, rate, 0, n));
      }
      return _Road(real, reversed, mono);
    });

List<_Road> _all(int seed, int rate) => [
  for (var r = 0; r < _seed(seed).count; r++) _road(seed, rate, r),
];

/// V: the first two consecutive pass-bys with the same length within 2 %
/// and the same `earlyHz` within 1 %, or null.
String? _judgeVariety(List<PassBy> road) {
  for (var i = 1; i < road.length; i++) {
    final a = road[i - 1];
    final b = road[i];
    if ((a.frames - b.frames).abs() <= 0.02 * b.frames &&
        (a.earlyHz - b.earlyHz).abs() <= 0.01 * b.earlyHz) {
      return 'V pass-bys ${i - 1} and $i repeat: ${a.frames} and ${b.frames} '
          'frames, ${a.earlyHz} and ${b.earlyHz} Hz';
    }
  }
  return null;
}

String _deg(double radians) => (radians * 180 / math.pi).toStringAsFixed(1);

void _print(int seed, int rate, int r, List<PassBy> road) {
  final roads = _seed(seed);
  final median = medianOf(road.map((p) => p.wholeBalance));
  final drift = road
      .map((p) => (p.wholeBalance - median).abs())
      .reduce(math.max<double>);
  final ratios = [for (final p in road) p.earlyHz / p.lateHz];
  print(
    'ROAD seed $seed $rate Hz road $r '
    '(${roads.metres(r).toStringAsFixed(1)} m, ${_deg(roads.angle(r))} deg): '
    'count ${road.length}, '
    'balance ${median.toStringAsFixed(4)} vs '
    '${expectedBalance(roads.metres(r), roads.angle(r)).toStringAsFixed(4)}, '
    'drift ${drift.toStringAsFixed(4)}, '
    'span ${medianOf([for (final p in road) (p.balance.last - p.balance.first).abs()]).toStringAsFixed(3)}, '
    'pitch ${medianOf(ratios).toStringAsFixed(4)} '
    '(${(100 * ratios.where((v) => v > 1).length / ratios.length).toStringAsFixed(0)} % above 1), '
    'peak ${medianOf(road.map((p) => p.peakDb)).toStringAsFixed(2)} dB',
  );
}

void main() {
  for (final seed in _seeds) {
    for (final rate in checkRates) {
      group('seed $seed, $rate Hz', () {
        for (var r = 0; r < _seed(seed).count; r++) {
          test('road $r: C, E, A, W, H and V hold', () {
            final roads = _seed(seed);
            final road = _road(seed, rate, r).real;
            _print(seed, rate, r, road);
            expect(road.length, greaterThanOrEqualTo(8), reason: 'C');
            final problems = [
              for (var i = 0; i < road.length; i++)
                if (judgeEnvelope(road[i]) case final p?) 'pass-by $i: $p',
              judgeBalance(
                road,
                expectedBalance(roads.metres(r), roads.angle(r)),
              ),
              judgeSweep(road),
              judgePitch(road),
              _judgeVariety(road),
            ].nonNulls;
            expect(problems, isEmpty);
          });
        }

        test('D: road levels follow their gains', () {
          final roads = _seed(seed);
          expect(
            judgeLevels(
              [for (final road in _all(seed, rate)) road.real],
              [for (var r = 0; r < roads.count; r++) roads.gain(r)],
            ),
            isNull,
          );
        });
      });
    }
  }

  group('negatives (seed $_threeRoads, 48000 Hz)', () {
    const seed = _threeRoads;
    const rate = 48000;

    test('N-A: a road judged at another road\'s place fails A2', () {
      final roads = _seed(seed);
      final expected = [
        for (var r = 0; r < roads.count; r++)
          expectedBalance(roads.metres(r), roads.angle(r)),
      ];
      var tried = 0;
      for (var a = 0; a < roads.count; a++) {
        for (var b = 0; b < roads.count; b++) {
          if ((expected[a] - expected[b]).abs() < 0.2) continue;
          tried++;
          final problem = judgeBalance(_road(seed, rate, a).real, expected[b]);
          print('N-A road $a at road $b\'s place: $problem');
          expect(problem, contains('A2'));
        }
      }
      expect(tried, greaterThan(0));
    });

    test('N-H: every pass-by reversed in time fails H', () {
      for (var r = 0; r < _seed(seed).count; r++) {
        final problem = judgePitch(_road(seed, rate, r).reversed);
        print('N-H road $r: $problem');
        expect(problem, isNotNull);
      }
    });

    test('N-E: windows of the bed fail E2', () {
      final bed = renderMaster(
        CitySoundscape(solo: {CityLayer.rumble, CityLayer.hum}),
        rate: rate,
        seed: seed,
        seconds: _seconds,
        params: _params,
      ).out;
      final windows = _road(seed, rate, 0).real;
      for (final w in windows) {
        final problem = judgeEnvelope(measure(bed, rate, w.start, w.end));
        expect(problem, contains('E2'), reason: '$w');
      }
      print('N-E: ${windows.length} bed windows fail E2');
    });

    test('N-W: every road summed to mono fails W2', () {
      for (var r = 0; r < _seed(seed).count; r++) {
        final problem = judgeSweep(_road(seed, rate, r).mono);
        print('N-W road $r: $problem');
        expect(problem, contains('W2'));
      }
    });

    test('N-D: the nearest and farthest gains swapped fail D', () {
      final roads = _seed(seed);
      final gains = [for (var r = 0; r < roads.count; r++) roads.gain(r)];
      final last = gains.length - 1;
      final first = gains[0];
      gains[0] = gains[last];
      gains[last] = first;
      final problem = judgeLevels([
        for (final road in _all(seed, rate)) road.real,
      ], gains);
      print('N-D: $problem');
      expect(problem, isNotNull);
    });
  });
}
