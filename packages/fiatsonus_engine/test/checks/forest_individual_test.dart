import 'dart:math' as math;

import 'package:fiatsonus_engine/fiatsonus_engine.dart';
import 'package:fiatsonus_engine/src/soundscapes/forest/forest_individuals.dart';
import 'package:test/test.dart';

import '../support/individual_windows.dart';

/// The individuals Forest draws when it is the first soundscape of a
/// `Master(seed: seed)`.
ForestIndividuals _individualsOf(int seed) {
  final probe = ForestSoundscape();
  Master(sampleRate: 48000, seed: seed).add(probe);
  return probe.individuals;
}

final _individuals = <int, ForestIndividuals>{};

ForestIndividuals _seed(int seed) =>
    _individuals.putIfAbsent(seed, () => _individualsOf(seed));

final _runs = <(int, int, int), List<IndividualWindow>>{};

/// Cricket [i] alone at defaults through a `Master(seed: seed)` of [rate],
/// rendered once.
List<IndividualWindow> _cricket(int i, int rate, {int seed = 1}) =>
    _runs.putIfAbsent(
      (i, rate, seed),
      () => measureIndividual(
        ForestSoundscape(solo: {ForestLayer.crickets}, cricket: i),
        rate,
        seed: seed,
        nominalHz: _seed(seed).crickets[i].hz,
      ),
    );

/// [windows] judged against cricket [i] of [seed].
List<String> _judge(List<IndividualWindow> windows, int i, {int seed = 1}) {
  final t = _seed(seed).crickets[i];
  return individualViolations(
    windows,
    pan: t.pan,
    hz: t.hz,
    chirpsPerSecond: t.chirpsPerSecond,
  );
}

Iterable<String> _codes(List<String> violations) =>
    violations.map((v) => v.substring(0, 2)).toSet();

double _median(List<double> values) {
  final sorted = [...values]..sort();
  final mid = sorted.length ~/ 2;
  return sorted.length.isOdd
      ? sorted[mid]
      : (sorted[mid - 1] + sorted[mid]) / 2;
}

void _printCricket(int i, int rate, int seed, List<IndividualWindow> windows) {
  final t = _seed(seed).crickets[i];
  final mean =
      windows.map((w) => w.balance).reduce((a, b) => a + b) / windows.length;
  final pitch = _median([for (final w in windows) w.pitchHz]);
  final gap = _median([for (final w in windows) w.medianGapSeconds]);
  final lengths = [
    for (final w in windows)
      for (final p in w.pauses) p.$2,
  ];
  final span = lengths.isEmpty
      ? 0.0
      : lengths.reduce(math.max<double>) - lengths.reduce(math.min<double>);
  print(
    'CRICKET $i $rate Hz seed $seed: '
    'mean balance ${mean.toStringAsFixed(4)} vs '
    '${math.sin(t.pan * math.pi / 2).toStringAsFixed(4)}, '
    'median pitch ${pitch.toStringAsFixed(1)} vs ${t.hz.toStringAsFixed(1)} Hz, '
    'median gap ${gap.toStringAsFixed(4)} vs '
    '${(1 / (t.chirpsPerSecond * 1.05)).toStringAsFixed(4)} s, '
    'pauses ${lengths.length}, length span ${span.toStringAsFixed(2)} s',
  );
  for (var w = 0; w < windows.length; w++) {
    print('  window $w: ${windows[w]}');
  }
}

/// Insects 1: every cricket and katydid slot sounds.
const _allInsects = {'insects': 1.0};

void main() {
  group('fixed-spot check: one cricket keeps its pan, pitch and tempo', () {
    const cases = [
      (cricket: 0, rate: 44100, seed: 1),
      (cricket: 0, rate: 48000, seed: 1),
      (cricket: 0, rate: 48000, seed: 2),
      (cricket: 1, rate: 48000, seed: 1),
      (cricket: 2, rate: 48000, seed: 1),
    ];
    for (final c in cases) {
      test('cricket ${c.cricket}, ${c.rate} Hz, seed ${c.seed} passes', () {
        final windows = _cricket(c.cricket, c.rate, seed: c.seed);
        _printCricket(c.cricket, c.rate, c.seed, windows);
        expect(_judge(windows, c.cricket, seed: c.seed), isEmpty);
      });
    }
  });

  group('place check: every insect holds its pan at Insects 1', () {
    test('each cricket within 0.03 of its pan, ordered as the pans', () {
      final crickets = _seed(1).crickets;
      final means = <double>[];
      for (var k = 0; k < crickets.length; k++) {
        final target = math.sin(crickets[k].pan * math.pi / 2);
        final balances = measureBalances(
          ForestSoundscape(solo: {ForestLayer.crickets}, cricket: k),
          48000,
          windows: 2,
          params: _allInsects,
        );
        print('CRICKET $k: balances $balances, pan gives $target');
        for (final b in balances) {
          expect((b - target).abs(), lessThanOrEqualTo(0.03));
        }
        means.add((balances[0] + balances[1]) / 2);
      }
      List<int> rank(List<double> v) =>
          List<int>.generate(v.length, (i) => i)
            ..sort((a, b) => v[a].compareTo(v[b]));
      expect(rank(means), rank([for (final t in crickets) t.pan]));
    });

    test('each katydid within 0.03 of its pan', () {
      final katydids = _seed(1).katydids;
      for (var j = 0; j < katydids.length; j++) {
        final target = math.sin(katydids[j].pan * math.pi / 2);
        final balances = measureBalances(
          ForestSoundscape(solo: {ForestLayer.katydids}, katydid: j),
          48000,
          windows: 2,
          params: _allInsects,
        );
        print('KATYDID $j: balances $balances, pan gives $target');
        for (final b in balances) {
          expect((b - target).abs(), lessThanOrEqualTo(0.03));
        }
      }
    });
  });

  group('fixed-spot negatives', () {
    test('N1: a window of another cricket fails P1, H1 and T1', () {
      final windows = [..._cricket(0, 48000)];
      windows[5] = _cricket(1, 48000)[5];
      final violations = _judge(windows, 0);
      print('N1: ${_codes(violations)}');
      expect(_codes(violations), containsAll(['P1', 'H1', 'T1']));
    });

    test('N2: one window with a pause repeated fails Q2', () {
      final own = _cricket(0, 48000);
      final paused = own.firstWhere((w) => w.pauses.isNotEmpty);
      final violations = _judge(List.filled(10, paused), 0);
      print('N2 (window ${own.indexOf(paused)}): ${_codes(violations)}');
      expect(_codes(violations), contains('Q2'));
    });

    test('N3: one window without a pause repeated fails Q1', () {
      // Every window of cricket 0 (seed 1, 48 kHz) holds a pause, so the
      // repeated window is its window 0 with the pauses taken out.
      final own = _cricket(0, 48000).first;
      final steady = IndividualWindow(
        balance: own.balance,
        pitchHz: own.pitchHz,
        medianGapSeconds: own.medianGapSeconds,
        pauses: const [],
        chirps: own.chirps,
      );
      final violations = _judge(List.filled(10, steady), 0);
      print('N3: ${_codes(violations)}');
      expect(_codes(violations), contains('Q1'));
    });

    test('N4: cricket 0 judged as cricket 1 fails P2, H2 and T2', () {
      final violations = _judge(_cricket(0, 48000), 1);
      print('N4: ${_codes(violations)}');
      expect(_codes(violations), containsAll(['P2', 'H2', 'T2']));
    });
  });
}
