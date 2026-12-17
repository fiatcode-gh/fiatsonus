import 'dart:typed_data';

import 'package:fiatsonus_engine/src/core/engine_constants.dart';
import 'package:fiatsonus_engine/src/soundscapes/forest/forest_chorus.dart';
import 'package:fiatsonus_engine/src/soundscapes/forest/forest_individuals.dart';
import 'package:fiatsonus_engine/src/soundscapes/forest/forest_recipe.dart';
import 'package:test/test.dart';

typedef R = ForestRecipe;

const _crickets = R.cricketSlots;
const _katydids = R.katydidSlots;
const _all = _crickets + _katydids;

/// A pause seen from outside: from the start of the block where the paused
/// flag went up to the start of the block where it went down.
typedef _Span = ({double start, double end});

/// Everything one timing run produced. Individuals are indexed crickets
/// first, then katydids (`_crickets + j`).
final class _Run {
  final int rate;
  final int blocks;
  final double blockSeconds;
  final ForestIndividuals individuals;

  /// Times in seconds of the events that sound, per individual.
  final List<List<double>> events = [for (var i = 0; i < _all; i++) []];

  /// `burstSeconds` of every sounding burst, per katydid.
  final List<List<double>> burstLengths = [
    for (var j = 0; j < _katydids; j++) [],
  ];

  /// Finished pauses per individual.
  final List<List<_Span>> pauses = [for (var i = 0; i < _all; i++) []];

  /// Start times of the blocks where a hush began.
  final List<double> hushes = [];

  /// Times a paused individual's query returned an event.
  int pausedEvents = 0;

  /// `tempo(k)` after each block, `blocks × 12`.
  final Float64List tempo;

  _Run(this.rate, this.blocks, this.individuals)
    : blockSeconds = kBlockFrames / rate,
      tempo = Float64List(blocks * _crickets);

  List<double> chirps(int k) => events[k];
  List<double> bursts(int j) => events[_crickets + j];

  bool isHush(double t) => hushes.contains(t);

  /// Whether a hush began inside [s] (its first block included).
  bool spansHush(_Span s) => hushes.any((h) => h >= s.start && h < s.end);

  /// Time of the first sounding event of [i] after the pause it was in at
  /// time [t].
  double comeBack(int i, double t) {
    final end = pauses[i].firstWhere((s) => s.start <= t && s.end > t).end;
    return events[i].firstWhere((e) => e >= end);
  }

  /// Gaps between consecutive sounding events of [i] with no pause between.
  List<double> openGaps(int i) {
    final e = events[i];
    final p = pauses[i];
    final out = <double>[];
    for (var n = 1; n < e.length; n++) {
      final a = e[n - 1];
      final b = e[n];
      if (p.any((s) => s.start <= b && s.end > a)) continue;
      out.add(b - a);
    }
    return out;
  }
}

final _cache = <String, _Run>{};

_Run _run(int seed, int rate, double seconds, {double warmth = 0.5}) =>
    _cache.putIfAbsent(
      '$seed $rate $seconds $warmth',
      () => _simulate(seed, rate, seconds, warmth),
    );

_Run _simulate(int seed, int rate, double seconds, double warmth) {
  final individuals = ForestIndividuals(seed);
  final chorus = ForestChorus(seed, individuals)..prepare(rate);
  final blocks = (seconds * rate / kBlockFrames).ceil();
  final run = _Run(rate, blocks, individuals);
  final scale = R.chirpRateScale(warmth);
  final wasPaused = List<bool>.filled(_all, false);
  final pauseStart = List<double>.filled(_all, 0);
  for (var b = 0; b < blocks; b++) {
    final t0 = b * run.blockSeconds;
    chorus.advance(kBlockFrames, scale);
    var newlyPaused = 0;
    for (var i = 0; i < _all; i++) {
      final cricket = i < _crickets;
      final j = i - _crickets;
      final pausedBefore = cricket
          ? chorus.cricketPaused(i)
          : chorus.katydidPaused(j);
      while (true) {
        final at = cricket
            ? chorus.nextChirp(i, kBlockFrames)
            : chorus.nextBurst(j, kBlockFrames);
        if (at < 0) break;
        if (pausedBefore) run.pausedEvents++;
        run.events[i].add(t0 + at / rate);
        if (!cricket) run.burstLengths[j].add(chorus.burstSeconds(j));
      }
      final paused = cricket
          ? chorus.cricketPaused(i)
          : chorus.katydidPaused(j);
      if (paused && !wasPaused[i]) {
        pauseStart[i] = t0;
        newlyPaused++;
      } else if (!paused && wasPaused[i]) {
        run.pauses[i].add((start: pauseStart[i], end: t0));
      }
      wasPaused[i] = paused;
    }
    if (newlyPaused >= 8) run.hushes.add(t0);
    for (var k = 0; k < _crickets; k++) {
      run.tempo[b * _crickets + k] = chorus.tempo(k);
    }
  }
  return run;
}

double _median(List<double> xs) {
  final s = [...xs]..sort();
  return s[s.length ~/ 2];
}

/// Seconds of a chirp of cricket [c] from its first pulse start to the end
/// of its last pulse.
double _chirpSeconds(CricketTraits c) =>
    ((c.pulses - 1) * R.pulsePeriodRatio + 1) * c.pulseSeconds;

void main() {
  test('crickets chirp at their own tempo, jittered within the drift band', () {
    final run = _run(1, 48000, 600);
    for (var k = 0; k < _crickets; k++) {
      final g = 1 / (run.individuals.crickets[k].chirpsPerSecond * 1.05);
      final gaps = run.openGaps(k);
      expect(gaps, isNotEmpty);
      expect(_median(gaps), closeTo(g, 0.08 * g), reason: 'cricket $k');
      for (final gap in gaps) {
        expect(
          gap,
          inInclusiveRange(0.95 * 0.94 * g, 1.05 * 1.07 * g),
          reason: 'cricket $k',
        );
      }
    }
  });

  test('Warmth scales the cricket tempo and leaves the katydids alone', () {
    final cold = _run(1, 48000, 600, warmth: 0);
    final mid = _run(1, 48000, 600);
    final warm = _run(1, 48000, 600, warmth: 1);
    for (var k = 0; k < _crickets; k++) {
      final m = _median(mid.openGaps(k));
      expect(
        _median(cold.openGaps(k)) / m,
        closeTo(1.75, 0.05 * 1.75),
        reason: 'cricket $k',
      );
      expect(
        _median(warm.openGaps(k)) / m,
        closeTo(0.7, 0.05 * 0.7),
        reason: 'cricket $k',
      );
    }
    for (var j = 0; j < _katydids; j++) {
      expect(cold.bursts(j).length, mid.bursts(j).length);
      expect(warm.bursts(j).length, mid.bursts(j).length);
    }
  });

  test('katydid bursts start 2..6 s apart and vary in length', () {
    final run = _run(1, 48000, 600);
    for (var j = 0; j < _katydids; j++) {
      final gaps = run.openGaps(_crickets + j);
      expect(gaps, isNotEmpty);
      for (final gap in gaps) {
        expect(gap, inInclusiveRange(2, 6), reason: 'katydid $j');
      }
      final lengths = run.burstLengths[j];
      for (final l in lengths) {
        expect(l, inInclusiveRange(0.3, 1.5), reason: 'katydid $j');
      }
      expect(lengths.toSet().length, greaterThanOrEqualTo(5));
    }
  });

  test('every cricket pauses on its own now and then, for 2..10 s', () {
    final run = _run(1, 48000, 3600);
    final slack = run.blockSeconds + 1e-9;
    for (var i = 0; i < _all; i++) {
      for (final s in run.pauses[i]) {
        final merged = !run.isHush(s.start) && run.spansHush(s);
        if (merged) continue;
        expect(
          s.end - s.start,
          inInclusiveRange(2 - slack, 10 + slack),
          reason: 'individual $i pause at ${s.start}',
        );
      }
    }
    for (var k = 0; k < _crickets; k++) {
      final own = run.pauses[k].where((s) => !run.isHush(s.start)).length;
      final pausedSeconds = run.pauses[k].fold<double>(
        0,
        (sum, s) => sum + s.end - s.start,
      );
      final expected = R.pauseChancePerSecond * (3600 - pausedSeconds);
      expect(own, greaterThanOrEqualTo(1), reason: 'cricket $k');
      expect(own, inInclusiveRange(expected / 3, expected * 3));
    }
    expect(run.pausedEvents, 0);
  });

  test('a hush stops everyone and they come back one by one', () {
    final run = _run(1, 48000, 3600);
    final b = run.blockSeconds;
    expect(run.hushes, isNotEmpty);
    expect(run.hushes.first, inInclusiveRange(12 - b, 30));
    for (var n = 1; n < run.hushes.length; n++) {
      expect(
        run.hushes[n] - run.hushes[n - 1],
        inInclusiveRange(40 - b, 120 + b),
      );
    }
    for (final h in run.hushes) {
      final pausedAt = <int>[];
      for (var i = 0; i < _all; i++) {
        final s = run.pauses[i].where((s) => s.start <= h && s.end > h);
        if (s.isEmpty) continue;
        pausedAt.add(i);
        expect(
          run.events[i].where((t) => t >= h && t < h + 2),
          isEmpty,
          reason: 'individual $i at the hush $h',
        );
      }
      if (h + 20 > 3600) continue;
      expect(pausedAt.length, _all, reason: 'hush at $h');
      final backAt = [for (var i = 0; i < _all; i++) run.comeBack(i, h)];
      expect(backAt.toSet().length, _all, reason: 'hush at $h');
      final sorted = [...backAt]..sort();
      expect(sorted.last - sorted.first, greaterThanOrEqualTo(3));
    }
  });

  test('the crickets come back in a different order after each hush', () {
    final run = _run(1, 48000, 3600);
    expect(run.hushes.length, greaterThanOrEqualTo(6));
    final orders = <String>{};
    for (final h in run.hushes.take(6)) {
      final backAt = [for (var k = 0; k < _crickets; k++) run.comeBack(k, h)];
      final order = [for (var k = 0; k < _crickets; k++) k]
        ..sort((a, c) => backAt[a].compareTo(backAt[c]));
      orders.add(order.join(','));
    }
    expect(orders.length, 6);
  });

  test('no minute of a cricket repeats another', () {
    final run = _run(1, 48000, 3600);
    final windows = <String>{};
    final chirps = run.chirps(0);
    for (var w = 0; w < 60; w++) {
      final inside = chirps.where((t) => t >= 60.0 * w && t < 60.0 * (w + 1));
      final list = inside.toList();
      final gaps = [
        for (var n = 1; n < list.length; n++)
          ((list[n] - list[n - 1]) * 1000).round(),
      ];
      windows.add(gaps.join(','));
    }
    expect(windows.length, 60);
  });

  test('tempos drift slowly toward the neighbours and stay in band', () {
    final run = _run(1, 48000, 3600);
    final crickets = run.individuals.crickets;
    final perMinute = (60 / run.blockSeconds).round();
    final step = R.driftPerMinute * run.blockSeconds / 60;
    double spread(int b) {
      var lo = double.infinity;
      var hi = 0.0;
      for (var k = 0; k < _crickets; k++) {
        final t = run.tempo[b * _crickets + k];
        if (t < lo) lo = t;
        if (t > hi) hi = t;
      }
      return hi / lo;
    }

    for (var k = 0; k < _crickets; k++) {
      final own = crickets[k].chirpsPerSecond;
      for (var b = 0; b < run.blocks; b++) {
        final t = run.tempo[b * _crickets + k];
        expect(t / own - 1, inInclusiveRange(-0.06 - 1e-12, 0.06 + 1e-12));
        if (b + perMinute < run.blocks) {
          final moved = (run.tempo[(b + perMinute) * _crickets + k] - t).abs();
          if (moved > (R.driftPerMinute + step) * own + 1e-12) {
            fail('cricket $k moved $moved in a minute from block $b');
          }
        }
      }
    }
    for (var b = 1; b < run.blocks; b++) {
      if (spread(b) > spread(b - 1) + 1e-12) {
        fail('tempo spread grew at block $b');
      }
    }
    final at600 = (600 / run.blockSeconds).round();
    expect(spread(at600), lessThan(spread(0)));
    var drifted = 0;
    for (var k = 0; k < _crickets; k++) {
      final ratio =
          run.tempo[at600 * _crickets + k] / crickets[k].chirpsPerSecond;
      if ((ratio - 1).abs() > 0.01) drifted++;
    }
    expect(drifted, greaterThanOrEqualTo(8));
  });

  test('a chirp or burst always ends before the next one starts', () {
    final run = _run(1, 48000, 600, warmth: 1);
    for (var k = 0; k < _crickets; k++) {
      final c = _chirpSeconds(run.individuals.crickets[k]);
      final e = run.chirps(k);
      for (var n = 1; n < e.length; n++) {
        expect(e[n] - e[n - 1], greaterThan(c), reason: 'cricket $k');
      }
    }
    for (var j = 0; j < _katydids; j++) {
      final e = run.bursts(j);
      for (var n = 1; n < e.length; n++) {
        expect(
          e[n] - e[n - 1],
          greaterThan(run.burstLengths[j][n - 1]),
          reason: 'katydid $j',
        );
      }
    }
  });

  test('event times do not depend on the sample rate', () {
    final a = _run(1, 44100, 300);
    final b = _run(1, 48000, 300);
    for (var i = 0; i < _all; i++) {
      expect(a.events[i].length, b.events[i].length, reason: 'individual $i');
      for (var n = 0; n < a.events[i].length; n++) {
        expect(
          a.events[i][n],
          closeTo(b.events[i][n], 0.1),
          reason: 'individual $i event $n',
        );
      }
    }
  });

  test('equal seeds give equal timelines, different seeds differ', () {
    final a = _run(1, 48000, 300);
    final again = _simulate(1, 48000, 300, 0.5);
    final other = _run(2, 48000, 300);
    for (var i = 0; i < _all; i++) {
      expect(again.events[i], a.events[i]);
    }
    expect([
      for (var i = 0; i < _all; i++) ...other.events[i],
    ], isNot([for (var i = 0; i < _all; i++) ...a.events[i]]));
  });

  test('a paused individual stays silent and its flag shows it', () {
    final run = _run(1, 48000, 600);
    expect(run.pausedEvents, 0);
    for (var i = 0; i < _all; i++) {
      expect(run.pauses[i], isNotEmpty, reason: 'individual $i');
      for (final s in run.pauses[i]) {
        expect(
          run.events[i].where((t) => t >= s.start && t < s.end),
          isEmpty,
          reason: 'individual $i pause at ${s.start}',
        );
      }
    }
  });
}
