import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fiatsonus_engine/src/core/engine_constants.dart';
import 'package:fiatsonus_engine/src/primitives/biquad.dart';
import 'package:fiatsonus_engine/src/primitives/noise_table.dart';
import 'package:fiatsonus_engine/src/soundscapes/forest/forest_recipe.dart';
import 'package:test/test.dart';

import '../../support/signals.dart';

typedef R = ForestRecipe;

const _eps = 1e-12;

/// Chirp duration in seconds (PLAN 3.2).
double _chirpSeconds(int pulses, double pulseSeconds) =>
    ((pulses - 1) * R.pulsePeriodRatio + 1) * pulseSeconds;

/// Longest chirp allowed at [chirpsPerSecond] (PLAN 3.2).
double _chirpLimit(double chirpsPerSecond) =>
    R.chirpMaxShare /
    (chirpsPerSecond *
        R.warmthMaxScale *
        (1 + R.driftBand) /
        (1 - R.chirpJitter));

double _spotGainFormula(double metres, double hz) => math.max(
  R.spotFloor,
  math.min(1, R.fullLevelMetres / metres) /
      math.sqrt(1 + math.pow(hz / (R.airCornerHzMetres / metres), 2)),
);

/// The band-pass's white-noise power gain is `α / (1 + α)`.
double _normFormula(double hz, double q, int rate) {
  final alpha = math.sin(2 * math.pi * hz / rate) / (2 * q);
  return 1 / (0.25 * math.sqrt(alpha / (1 + alpha)));
}

void _expectPermutation(List<int> table, int n, String name) {
  expect(table.length, n, reason: name);
  expect(table.toSet(), {for (var i = 0; i < n; i++) i}, reason: name);
}

void main() {
  test('params: ids, labels and defaults', () {
    final p = R.params;
    expect(p.map((s) => s.id), ['insects', 'warmth', 'wind']);
    expect(p.map((s) => s.label), ['Insects', 'Warmth', 'Wind']);
    expect(p.map((s) => s.defaultValue), [0.5, 0.5, 0.3]);
  });

  test('cricketCount: 3 at 0, 8 at 0.5, 12 at 1, never decreasing', () {
    expect(R.cricketCount(0), 3);
    expect(R.cricketCount(0.5), 8);
    expect(R.cricketCount(1), 12);
    var last = R.cricketCount(0);
    for (var i = 0; i <= 100; i++) {
      final c = R.cricketCount(i / 100);
      expect(c, inInclusiveRange(3, 12));
      expect(c, greaterThanOrEqualTo(last), reason: 'insects ${i / 100}');
      last = c;
    }
  });

  test('katydidCount: 0 at 0, 2 at 0.5, 4 at 1, never decreasing', () {
    expect(R.katydidCount(0), 0);
    expect(R.katydidCount(0.5), 2);
    expect(R.katydidCount(1), 4);
    var last = R.katydidCount(0);
    for (var i = 0; i <= 100; i++) {
      final c = R.katydidCount(i / 100);
      expect(c, inInclusiveRange(0, 4));
      expect(c, greaterThanOrEqualTo(last), reason: 'insects ${i / 100}');
      last = c;
    }
  });

  test('chirpRateScale: 0.6 at 0, 1.05 at 0.5, 1.5 at 1', () {
    expect(R.chirpRateScale(0), closeTo(0.6, _eps));
    expect(R.chirpRateScale(0.5), closeTo(1.05, _eps));
    expect(R.chirpRateScale(1), closeTo(1.5, _eps));
  });

  test('leaves: band follows the walk, level and walk speed follow wind', () {
    expect(R.leavesHz(-1), closeTo(R.leavesLowHz, 1e-9));
    expect(R.leavesHz(1), closeTo(R.leavesHighHz, 1e-9));
    expect(
      R.leavesHz(0),
      closeTo(math.sqrt(R.leavesLowHz * R.leavesHighHz), 1e-9),
    );
    expect(R.leavesLevel(0), 0);
    expect(R.walkRateScale(0), closeTo(0.5, _eps));
    expect(R.walkRateScale(1), closeTo(2.0, _eps));
  });

  test('gust: 0 without wind, equals wind at walk +1, stays in 0..wind', () {
    for (var w = 0; w <= 10; w++) {
      final wind = w / 10;
      expect(R.gust(0, w / 5 - 1), 0);
      expect(R.gust(wind, 1), closeTo(wind, _eps));
      for (var k = 0; k <= 20; k++) {
        final g = R.gust(wind, k / 10 - 1);
        expect(g, inInclusiveRange(0, wind + _eps), reason: 'wind $wind');
      }
    }
  });

  test('rustleRate: none up to gust 0.5, the maximum at 1', () {
    for (var i = 0; i <= 50; i++) {
      expect(R.rustleRate(i / 100), 0, reason: 'gust ${i / 100}');
    }
    expect(R.rustleRate(1), closeTo(R.rustleMaxRate, _eps));
    final wind = R.params[2].defaultValue;
    for (var k = 0; k <= 20; k++) {
      expect(R.rustleRate(R.gust(wind, k / 10 - 1)), 0);
    }
  });

  test('spotGain: the formula, the floor and monotone falls', () {
    for (final hz in [3500.0, 9000.0]) {
      for (final m in [2.0, 3.0, 6.0, 20.0]) {
        expect(R.spotGain(m, hz), closeTo(_spotGainFormula(m, hz), _eps));
      }
      expect(R.spotGain(20, hz), R.spotFloor);
    }
    for (var mi = 0; mi <= 36; mi++) {
      final m = 2 + mi * 0.5;
      for (var hi = 0; hi <= 55; hi++) {
        final hz = 3500.0 + hi * 100;
        final g = R.spotGain(m, hz);
        expect(g, inInclusiveRange(R.spotFloor, 1), reason: '$m m $hz Hz');
        if (mi > 0) {
          expect(g, lessThanOrEqualTo(R.spotGain(m - 0.5, hz)));
        }
        if (hi > 0) {
          expect(g, lessThanOrEqualTo(R.spotGain(m, hz - 100)));
        }
      }
    }
  });

  test('bandNoiseNorm: the formula', () {
    expect(
      R.bandNoiseNorm(4500, 8, 48000),
      closeTo(_normFormula(4500, 8, 48000), _eps),
    );
    expect(
      R.bandNoiseNorm(7500, 4, 44100),
      closeTo(_normFormula(7500, 4, 44100), _eps),
    );
  });

  test('bandNoiseNorm is the exact power gain of the band-pass', () {
    for (final (hz, q, rate) in [
      (4500.0, 8.0, 48000),
      (6000.0, 3.0, 44100),
      (9000.0, 6.0, 44100),
      (9000.0, 6.0, 48000),
    ]) {
      final impulse = Float32List(rate)..[0] = 1;
      (Biquad()
            ..prepare(rate)
            ..set(BiquadType.bandPass, hz, q))
          .processMono(impulse, 0, impulse.length);
      var gain = 0.0;
      for (final y in impulse) {
        gain += y * y;
      }
      final norm = R.bandNoiseNorm(hz, q, rate);
      expect(
        0.0625 * norm * norm * gain,
        closeTo(1, 1e-5),
        reason: '$hz Hz Q $q at $rate',
      );
    }
  });

  test('bandNoiseNorm brings band-passed table noise to RMS 1', () {
    for (final (hz, q, rate) in [
      (4500.0, 8.0, 48000),
      (7500.0, 4.0, 44100),
      (9000.0, 6.0, 44100),
    ]) {
      final white = NoiseBank(rate, 1).white;
      final buf = Float32List(10 * rate);
      white.readMono(buf, 0, 0, 0, buf.length);
      final bp = Biquad()
        ..prepare(rate)
        ..set(BiquadType.bandPass, hz, q);
      bp.processMono(buf, 0, buf.length);
      final norm = R.bandNoiseNorm(hz, q, rate);
      for (var i = 0; i < buf.length; i++) {
        buf[i] *= norm;
      }
      expect(
        ratioDb(rms(buf, rate ~/ 10), 1).abs(),
        lessThanOrEqualTo(0.3),
        reason: '$hz Hz Q $q at $rate',
      );
    }
  });

  test('fitChirp keeps every chirp inside its limit', () {
    for (var pulses = 3; pulses <= 6; pulses++) {
      for (var p = 0; p < 16; p++) {
        final pulse = 0.010 + 0.001 * p;
        for (var r = 0; r <= 20; r++) {
          final rate = 1 + r * 0.1;
          final (n, s) = R.fitChirp(pulses, pulse, rate);
          final why = '$pulses × $pulse s at $rate/s';
          expect(n, inInclusiveRange(3, 6), reason: why);
          expect(n, lessThanOrEqualTo(pulses), reason: why);
          expect(s, inInclusiveRange(0.010, 0.025), reason: why);
          expect(s, lessThanOrEqualTo(pulse), reason: why);
          final limit = _chirpLimit(rate);
          expect(
            _chirpSeconds(n, s),
            lessThanOrEqualTo(limit * (1 + _eps)),
            reason: why,
          );
          if (_chirpSeconds(pulses, pulse) <= limit) {
            expect((n, s), (pulses, pulse), reason: why);
          }
        }
      }
    }
  });

  test('voice and level budgets hold', () {
    expect(
      R.cricketSlots + R.katydidSlots + R.rustleVoices,
      lessThanOrEqualTo(kMaxVoices),
    );
    expect(
      R.rustleMaxRate * R.rustleMaxSeconds,
      lessThanOrEqualTo(0.6 * R.rustleVoices),
    );
    expect(R.rustleMaxLevel * R.rustleGain, lessThanOrEqualTo(4));
    expect(R.katydidMinGapSeconds, greaterThan(R.katydidMaxBurstSeconds));
  });

  test('strata tables are permutations; pulses hold 3..6 three times each', () {
    _expectPermutation(R.cricketPanOrder, 12, 'cricketPanOrder');
    _expectPermutation(R.cricketMetresOrder, 12, 'cricketMetresOrder');
    _expectPermutation(R.cricketPitchOrder, 12, 'cricketPitchOrder');
    _expectPermutation(R.cricketTempoOrder, 12, 'cricketTempoOrder');
    _expectPermutation(R.cricketLengthOrder, 12, 'cricketLengthOrder');
    _expectPermutation(R.katydidPanOrder, 4, 'katydidPanOrder');
    _expectPermutation(R.katydidMetresOrder, 4, 'katydidMetresOrder');
    _expectPermutation(R.katydidPitchOrder, 4, 'katydidPitchOrder');
    _expectPermutation(R.katydidQOrder, 4, 'katydidQOrder');
    _expectPermutation(R.katydidPulseOrder, 4, 'katydidPulseOrder');
    expect(R.cricketPulses.length, 12);
    for (var n = 3; n <= 6; n++) {
      expect(R.cricketPulses.where((p) => p == n).length, 3, reason: '$n');
    }
  });
}
