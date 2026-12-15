import 'dart:typed_data';

import 'package:fiatsonus_engine/fiatsonus_engine.dart';
import 'package:test/test.dart';

import '../support/fake_soundscape.dart';
import '../support/grain_sweep.dart';
import '../support/spot_windows.dart';
import '../support/stream_variants.dart';
import 'soundscape_checks.dart';

const _config = SoundscapeCheckConfig(
  id: 'stream',
  lufsMin: -21.0,
  lufsMax: -19.0,
  edgeLufsMin: -50.0,
  edgeLufsMax: -8.0,
  levelSeconds: 60,
  // Kept at 0.5 while the fade-law check passes at both rates (the limiter
  // must stay linear, peak under 16000). The 55 s default render peaks at
  // 8687 (44.1 kHz) and 8946 (48 kHz) at 0.5.
  stressGain: 0.5,
  makeClickScape: streamWithoutGrains,
);

/// Params of the grain sweep check, each swept with every other param at its
/// default.
const _grainSweepParams = ['flow', 'size', 'rockiness', 'distance'];

/// Host of the grain sweep's negative: the full mix at Distance 1. On the
/// grains alone the sparse Flow 0 bubbles, starting from near silence, set a
/// static reference (z ≈ 21–23) above the 0.1 click's local z (≈ 13–15); the
/// rush fills those gaps and the distance low-pass softens the bubble onsets,
/// so the statics fall under the click.
const _clickHostBase = {'distance': 1.0};

/// A 60 s render of [scape] with [params].
MasterRun _render(StreamSoundscape scape, int rate, Map<String, double> p) =>
    renderMaster(scape, rate: rate, seconds: 60, params: p);

/// Loudness over 10 s..60 s of a 60 s render of [scape] with [params].
double _lufs(StreamSoundscape scape, int rate, Map<String, double> params) =>
    _render(scape, rate, params).lufs(10, 60);

/// Largest allowed distance of a window's balance from its spot's mean (F1).
const double _balanceDrift = 0.03;

/// Largest allowed loudness spread of a spot over its windows, LU (F2).
const double _maxSpread = 2.0;

/// Smallest allowed gap between neighbouring spot balances (D1).
const double _minBalanceGap = 0.01;

/// Smallest allowed span of the spot balances (D1).
const double _minBalanceSpan = 1.0;

/// Smallest allowed span of the spots' mean loudness, LU (D2).
const double _minLoudnessSpan = 4.0;

double _mean(List<double> values) =>
    values.reduce((a, b) => a + b) / values.length;

/// Indices `0..values.length-1` ordered by [values], ascending.
List<int> _rank(List<double> values) =>
    List<int>.generate(values.length, (i) => i)
      ..sort((a, b) => values[a].compareTo(values[b]));

/// Every way [spots] (one per spot, in spot order) break the spot check
/// against the spots' [pans]; empty when the check passes.
///
/// F1 each window's balance within 0.03 of its spot's mean; F2 each spot's
/// spread at most 2.0 LU; D0 the spots ordered by mean balance as by pan;
/// D1 sorted mean balances at least 0.01 apart and spanning at least 1.0;
/// D2 mean loudness spanning at least 4.0 LU.
List<String> spotViolations(List<SpotWindows> spots, List<double> pans) {
  final violations = <String>[];
  final balances = <double>[];
  final loudness = <double>[];
  for (var i = 0; i < spots.length; i++) {
    final spot = spots[i];
    final mean = _mean(spot.balance);
    balances.add(mean);
    loudness.add(_mean(spot.lufs));
    var drift = 0.0;
    for (final b in spot.balance) {
      final d = (b - mean).abs();
      if (d > drift) drift = d;
    }
    if (drift > _balanceDrift) {
      violations.add('F1 spot $i: balance drifts $drift from its mean $mean');
    }
    if (spot.spread > _maxSpread) {
      violations.add('F2 spot $i: spread ${spot.spread} LU');
    }
  }
  final byBalance = _rank(balances);
  final byPan = _rank(pans);
  if (byBalance.join(',') != byPan.join(',')) {
    violations.add('D0: balance order $byBalance, pan order $byPan');
  }
  final sorted = [...balances]..sort();
  for (var i = 1; i < sorted.length; i++) {
    final gap = sorted[i] - sorted[i - 1];
    if (gap < _minBalanceGap) violations.add('D1: balance gap $gap');
  }
  final span = sorted.last - sorted.first;
  if (span < _minBalanceSpan) violations.add('D1: balance span $span');
  final loudSpan =
      loudness.reduce((a, b) => a > b ? a : b) -
      loudness.reduce((a, b) => a < b ? a : b);
  if (loudSpan < _minLoudnessSpan) {
    violations.add('D2: loudness span $loudSpan LU');
  }
  return violations;
}

/// The pans of the spots Stream draws when it is the first soundscape of a
/// `Master(seed: seed)` (scape seed `Rng.mix(seed, 100)`).
List<double> _pansOf(int seed) {
  final probe = StreamSoundscape();
  Master(sampleRate: 48000, seed: seed).add(probe);
  final spots = probe.spots;
  return [for (var i = 0; i < spots.count; i++) spots.pan(i)];
}

/// Seed 1's spot pans, in spot order.
final _seedOnePans = _pansOf(1);

/// The grain layers of spot [i] alone, through a `Master(seed: seed)`.
SpotWindows _spot(int i, int rate, {int seed = 1}) => measureSpot(
  StreamSoundscape(solo: streamGrainLayers, spot: i),
  rate,
  seed: seed,
);

final _spotRuns = <int, List<SpotWindows>>{};

/// Seed 1's per-spot windows at [rate], rendered once.
List<SpotWindows> _seedOneSpots(int rate) => _spotRuns.putIfAbsent(
  rate,
  () => [for (var i = 0; i < _seedOnePans.length; i++) _spot(i, rate)],
);

void _printSpots(int rate, List<SpotWindows> spots) {
  final balances = [for (final s in spots) _mean(s.balance)]..sort();
  final loudness = [for (final s in spots) _mean(s.lufs)];
  final gaps = [
    for (var i = 1; i < balances.length; i++) balances[i] - balances[i - 1],
  ];
  print(
    'SPOTS $rate Hz: balance span '
    '${(balances.last - balances.first).toStringAsFixed(3)}, '
    'smallest gap ${gaps.reduce((a, b) => a < b ? a : b).toStringAsFixed(3)}, '
    'loudness span '
    '${(loudness.reduce((a, b) => a > b ? a : b) - loudness.reduce((a, b) => a < b ? a : b)).toStringAsFixed(2)} LU, '
    'spreads ${[for (final s in spots) s.spread.toStringAsFixed(2)]}',
  );
}

void main() {
  defineSoundscapeChecks(_config);

  group('S8: a master fault resets the stream', () {
    for (final rate in checkRates) {
      test('$rate Hz', () {
        final stream = StreamSoundscape();
        final fake = FakeSoundscape(left: 0, right: 0)..faultAtBlock = 400;
        final master = Master(sampleRate: rate, seed: 1)
          ..add(stream)
          ..add(fake)
          ..start(stream.id)
          ..start(fake.id);
        final out = Int16List(kBlockFrames * 2);
        for (var b = 0; b < 400; b++) {
          master.render(out, kBlockFrames);
        }
        expect(stream.isQuiet, isFalse);

        master.render(out, kBlockFrames);
        expect(out, everyElement(0));
        expect(master.faultBlocks, 1);
        expect(stream.isQuiet, isTrue);

        master.render(out, kBlockFrames);
        expect(stream.isQuiet, isFalse);
        expect(master.faultBlocks, 1);
      });
    }
  });

  group('S4: no layer is hidden', () {
    const configurations = <String, Map<String, double>>{
      'defaults': {},
      'flow 0': {'flow': 0.0},
      'size 0': {'size': 0.0},
      'rockiness 0': {'rockiness': 0.0},
      'distance 0': {'distance': 0.0},
    };
    for (final rate in checkRates) {
      for (final MapEntry(key: name, value: params) in configurations.entries) {
        test('$rate Hz: $name', () {
          final full = _lufs(StreamSoundscape(), rate, params);
          for (final layer in StreamLayer.values) {
            expect(
              _lufs(StreamSoundscape(solo: {layer}), rate, params),
              greaterThanOrEqualTo(full - 22.0),
              reason: '${layer.name} (full mix $full LUFS)',
            );
          }
        });
      }
    }
  });

  group('grain sweeps click no more than the static grains', () {
    for (final rate in checkRates) {
      for (final paramId in _grainSweepParams) {
        test('$rate Hz: $paramId 0 -> 1 -> 0', () {
          final ratio = grainSweepRatio(streamGrainsOnly, rate, paramId, {});
          print('SWEEP $rate Hz $paramId: $ratio');
          expect(
            ratio,
            lessThanOrEqualTo(grainSweepTolerance),
            reason: 'sweep / static maxJumpZ = $ratio',
          );
        });
      }

      test('$rate Hz: a click on a flow change fails the comparison '
          '(full mix, distance 1)', () {
        final ratio = grainSweepRatio(
          () => ClickOnRise(StreamSoundscape(), 'flow', 0.1),
          rate,
          'flow',
          _clickHostBase,
        );
        print('SWEEP NEGATIVE $rate Hz flow: $ratio');
        expect(
          ratio,
          greaterThan(grainSweepTolerance),
          reason: 'sweep / static maxJumpZ = $ratio',
        );
      });
    }
  });

  group('spot check: each spot holds its place, the spots differ', () {
    for (final rate in checkRates) {
      test('$rate Hz: seed 1 passes', () {
        final spots = _seedOneSpots(rate);
        _printSpots(rate, spots);
        expect(spotViolations(spots, _seedOnePans), isEmpty);
      });

      test('$rate Hz: a spot that moves halfway fails F1', () {
        final pans = _seedOnePans;
        final moved = _pansOf(2);
        final shared = pans.length < moved.length ? pans.length : moved.length;
        var index = 0;
        var shift = 0.0;
        for (var i = 0; i < shared; i++) {
          final d = (pans[i] - moved[i]).abs();
          if (d > shift) {
            shift = d;
            index = i;
          }
        }
        expect(shift, greaterThan(0.1), reason: 'the spots must move');

        final other = _spot(index, rate, seed: 2);
        final spots = [..._seedOneSpots(rate)];
        final own = spots[index];
        spots[index] = SpotWindows(
          [
            for (var w = 0; w < own.lufs.length; w++)
              (w == 1 || w == 3 ? other : own).lufs[w],
          ],
          [
            for (var w = 0; w < own.balance.length; w++)
              (w == 1 || w == 3 ? other : own).balance[w],
          ],
        );
        final violations = spotViolations(spots, pans);
        print('N1 $rate Hz: spot $index pan shift $shift -> $violations');
        expect(violations.where((v) => v.startsWith('F1')), isNotEmpty);
      });

      test('$rate Hz: one render for every spot fails D1 and D2', () {
        final pans = _seedOnePans;
        final all = measureSpot(streamGrainsOnly(), rate);
        final violations = spotViolations([for (final _ in pans) all], pans);
        print('N2 $rate Hz: $violations');
        expect(violations.where((v) => v.startsWith('D1')), isNotEmpty);
        expect(violations.where((v) => v.startsWith('D2')), isNotEmpty);
      });
    }
  });
}
