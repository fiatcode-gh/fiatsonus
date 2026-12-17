import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fiatsonus_engine/src/core/engine_constants.dart';
import 'package:fiatsonus_engine/src/primitives/noise_table.dart';
import 'package:fiatsonus_engine/src/primitives/panner.dart';
import 'package:fiatsonus_engine/src/soundscapes/forest/forest_individuals.dart';
import 'package:fiatsonus_engine/src/soundscapes/forest/forest_voice.dart';
import 'package:test/test.dart';

import '../../support/signals.dart';

const _rates = [44100, 48000];
const _level = 0.5;

final _whites = <int, NoiseTable>{};

NoiseTable _white(int rate) => _whites.putIfAbsent(
  rate,
  () => NoiseTable.generate(NoiseColor.white, rate, 7),
);

typedef _Render = void Function(
  Float32List l,
  Float32List r,
  int frames,
  Float32List s,
);

/// Renders whole blocks covering [frames] into fresh buffers. Each block
/// buffer starts at [fill] (the voices add) and the scratch buffer is
/// garbage. [before] runs before each block with the block's first frame.
(Float32List, Float32List) _run(
  _Render render,
  int frames, {
  double fill = 0.0,
  void Function(int start)? before,
}) {
  final blocks = (frames + kBlockFrames - 1) ~/ kBlockFrames;
  final l = Float32List(blocks * kBlockFrames);
  final r = Float32List(blocks * kBlockFrames);
  final bl = Float32List(kBlockFrames);
  final br = Float32List(kBlockFrames);
  final scratch = Float32List(kBlockFrames);
  for (var b = 0; b < blocks; b++) {
    final start = b * kBlockFrames;
    before?.call(start);
    bl.fillRange(0, kBlockFrames, fill);
    br.fillRange(0, kBlockFrames, fill);
    scratch.fillRange(0, kBlockFrames, double.nan);
    render(bl, br, kBlockFrames, scratch);
    l.setRange(start, start + kBlockFrames, bl);
    r.setRange(start, start + kBlockFrames, br);
  }
  return (l, r);
}

/// Runs of nonzero samples in [x] as (start, length).
List<(int, int)> _runs(Float32List x) {
  final out = <(int, int)>[];
  var i = 0;
  while (i < x.length) {
    if (x[i] == 0.0) {
      i++;
      continue;
    }
    final start = i;
    while (i < x.length && x[i] != 0.0) {
      i++;
    }
    out.add((start, i - start));
  }
  return out;
}

double _peak(Float32List x, int start, int end) {
  var m = 0.0;
  for (var i = start; i < end; i++) {
    final a = x[i].abs();
    if (a > m) m = a;
  }
  return m;
}

double _energy(Float32List x, int start, int end) {
  var e = 0.0;
  for (var i = start; i < end; i++) {
    e += x[i] * x[i];
  }
  return e;
}

/// Interpolated positions of the sign changes of `x[start..end)`.
List<double> _crossings(Float32List x, int start, int end) {
  final out = <double>[];
  for (var i = start + 1; i < end; i++) {
    final a = x[i - 1], b = x[i];
    if ((a < 0 && b >= 0) || (a > 0 && b <= 0)) {
      out.add(i - 1 + a / (a - b));
    }
  }
  return out;
}

/// Mean distance between consecutive crossings, in samples.
double _halfPeriod(List<double> c) => (c.last - c.first) / (c.length - 1);

void _fft(Float64List re, Float64List im) {
  final n = re.length;
  for (var i = 1, j = 0; i < n; i++) {
    var bit = n >> 1;
    for (; j & bit != 0; bit >>= 1) {
      j ^= bit;
    }
    j ^= bit;
    if (i < j) {
      var t = re[i];
      re[i] = re[j];
      re[j] = t;
      t = im[i];
      im[i] = im[j];
      im[j] = t;
    }
  }
  for (var len = 2; len <= n; len <<= 1) {
    final w = -2 * math.pi / len;
    for (var i = 0; i < n; i += len) {
      for (var k = 0; k < len ~/ 2; k++) {
        final c = math.cos(w * k), s = math.sin(w * k);
        final a = i + k, b = a + len ~/ 2;
        final xr = re[b] * c - im[b] * s;
        final xi = re[b] * s + im[b] * c;
        re[b] = re[a] - xr;
        im[b] = im[a] - xi;
        re[a] += xr;
        im[a] += xi;
      }
    }
  }
}

/// Welch power spectrum of `x[start..end)`: Hann segments of [n], hop n/2.
Float64List _spectrum(Float32List x, int start, int end, int n) {
  final power = Float64List(n ~/ 2 + 1);
  final re = Float64List(n), im = Float64List(n);
  for (var s = start; s + n <= end; s += n ~/ 2) {
    for (var i = 0; i < n; i++) {
      re[i] = x[s + i] * (0.5 - 0.5 * math.cos(2 * math.pi * i / n));
      im[i] = 0;
    }
    _fft(re, im);
    for (var k = 0; k <= n ~/ 2; k++) {
      power[k] += re[k] * re[k] + im[k] * im[k];
    }
  }
  return power;
}

CricketTraits _cricket({
  double pan = 0,
  double hz = 4321,
  double pulseSeconds = 0.015,
  int pulses = 4,
}) => CricketTraits(
  pan: pan,
  metres: 3,
  hz: hz,
  chirpsPerSecond: 2,
  pulseSeconds: pulseSeconds,
  gain: 1,
  pulses: pulses,
);

KatydidTraits _katydid({
  double pan = 0,
  double hz = 7500,
  double q = 4.5,
  double pulseHz = 50,
}) =>
    KatydidTraits(pan: pan, metres: 3, hz: hz, q: q, pulseHz: pulseHz, gain: 1);

CricketVoice _cricketVoice(
  int rate,
  CricketTraits t, {
  double noiseShare = 0,
  double ramp = 0,
  double droop = 0,
  int noisePos = 0,
}) =>
    CricketVoice(noiseShare: noiseShare, chirpRampDb: ramp, pulseDroop: droop)
      ..prepare(rate, t, _white(rate), noisePos);

KatydidVoice _katydidVoice(
  int rate,
  KatydidTraits t, {
  double duty = 1.0,
  int noisePos = 0,
}) => KatydidVoice(duty: duty)..prepare(rate, t, _white(rate), noisePos);

int _pulseLen(CricketTraits t, int rate) => (t.pulseSeconds * rate).round();

int _pulsePeriod(CricketTraits t, int rate) =>
    (t.pulseSeconds * 1.8 * rate).round();

int _chirpFrames(CricketTraits t, int rate) =>
    (t.pulses - 1) * _pulsePeriod(t, rate) + _pulseLen(t, rate);

int _kPeriod(KatydidTraits t, int rate) => (rate / t.pulseHz).round();

int _kLen(KatydidTraits t, int rate, double duty) =>
    math.max(8, (duty * rate / t.pulseHz).round());

int _kPulses(KatydidTraits t, double seconds) =>
    math.max(1, (seconds * t.pulseHz).floor());

int _burstFrames(KatydidTraits t, int rate, double seconds, double duty) =>
    (_kPulses(t, seconds) - 1) * _kPeriod(t, rate) + _kLen(t, rate, duty);

/// Traits for the envelope tests: 1152 samples per pulse (a multiple of the
/// carrier period) and a carrier of 24 samples per cycle, so carrier peaks
/// land on samples and mirror around the pulse centre.
CricketTraits _exactCricket(int rate, {int pulses = 3}) =>
    _cricket(hz: rate / 24, pulseSeconds: 1152 / rate, pulses: pulses);

void main() {
  group('CricketVoice', () {
    test('silent before begin; begin zeroes the offset and the first '
        'envelope sample; the voice adds', () {
      for (final rate in _rates) {
        for (final offset in [0, 37, 255]) {
          final why = '$rate offset $offset';
          final v = _cricketVoice(rate, _cricket());
          expect(v.isActive, isFalse, reason: why);
          final (l0, r0) = _run(v.render, 2 * kBlockFrames, fill: 0.25);
          expect(l0.every((x) => x == 0.25), isTrue, reason: why);
          expect(r0.every((x) => x == 0.25), isTrue, reason: why);

          v.begin(offset, _level, 1.0);
          expect(v.isActive, isTrue, reason: why);
          final (l, r) = _run(v.render, 2 * kBlockFrames, fill: 0.25);
          for (var i = 0; i <= offset; i++) {
            expect(l[i], 0.25, reason: '$why sample $i');
            expect(r[i], 0.25, reason: '$why sample $i');
          }
          expect(l[offset + 1], isNot(0.25), reason: why);
        }
      }
    });

    test('chirp shape: pulses, spacing, length, zeros, end', () {
      for (final rate in _rates) {
        for (final pulses in [3, 5, 6]) {
          final t = _cricket(pulses: pulses, pulseSeconds: 0.013);
          final why = '$rate $pulses pulses';
          const offset = 100;
          final end = offset + _chirpFrames(t, rate);
          final v = _cricketVoice(rate, t)..begin(offset, _level, 1.0);
          final (l, r) = _run(
            v.render,
            end + 2 * kBlockFrames,
            before: (s) {
              if (s > 0) expect(v.isActive, s < end, reason: '$why at $s');
            },
          );
          expect(v.isActive, isFalse, reason: why);
          for (final ch in [l, r]) {
            final runs = _runs(ch);
            expect(runs.length, pulses, reason: why);
            for (var k = 0; k < pulses; k++) {
              final (start, length) = runs[k];
              expect(
                start,
                offset + 1 + k * _pulsePeriod(t, rate),
                reason: '$why pulse $k',
              );
              expect(length, _pulseLen(t, rate) - 1, reason: '$why pulse $k');
            }
          }
        }
      }
    });

    test('envelope: peak at level, zero start, quiet end, symmetric', () {
      for (final rate in _rates) {
        final t = _exactCricket(rate);
        const offset = 3;
        const n = 1152;
        final v = _cricketVoice(rate, t)..begin(offset, _level, 1.0);
        final (l, _) = _run(v.render, offset + n + 1);
        final x = Float32List.sublistView(l, offset, offset + n + 1);
        final why = '$rate';
        final full = _level * Panner.left(0);
        expect(_peak(x, 0, n), closeTo(full, 0.01 * full), reason: why);
        expect(x[0], 0.0, reason: why);
        expect(x[n - 1].abs(), lessThan(1e-3 * _level), reason: why);

        final slice = (rate / 1000).round();
        for (var k = 0; (k + 1) * slice <= n ~/ 2; k++) {
          final a = k * slice, b = a + slice;
          expect(
            _peak(x, a, b),
            closeTo(_peak(x, n - b + 1, n - a + 1), 2e-3 * _level),
            reason: '$why slice $k',
          );
        }
      }
    });

    test('pitch: carrier at hz × pitchScale', () {
      for (final rate in _rates) {
        final t = _cricket(hz: 4000, pulseSeconds: 0.025);
        final n = _pulseLen(t, rate);
        final v = _cricketVoice(rate, t)..begin(0, _level, 1.1);
        final (l, _) = _run(v.render, n);
        final hz = rate / (2 * _halfPeriod(_crossings(l, 1, n)));
        expect(hz, closeTo(4400, 44), reason: '$rate');
      }
    });

    test('pulseDroop 0.02 lengthens the last quarter by 0.5..2.5 %', () {
      for (final rate in _rates) {
        final t = _cricket(hz: 4000, pulseSeconds: 0.025);
        final n = _pulseLen(t, rate);
        final v = _cricketVoice(rate, t, droop: 0.02)..begin(0, _level, 1.0);
        final (l, _) = _run(v.render, n);
        final first = _halfPeriod(_crossings(l, 1, n ~/ 4));
        final last = _halfPeriod(_crossings(l, 3 * n ~/ 4, n));
        expect(
          last / first - 1,
          inInclusiveRange(0.005, 0.025),
          reason: '$rate',
        );
      }
    });

    test('chirpRampDb: pulses rise to level; 0 keeps them alike', () {
      for (final rate in _rates) {
        final t = _exactCricket(rate, pulses: 4);
        final period = _pulsePeriod(t, rate);
        final full = _level * Panner.left(0);
        for (final ramp in [6.0, 0.0]) {
          final why = '$rate ramp $ramp';
          final v = _cricketVoice(rate, t, ramp: ramp)..begin(0, _level, 1.0);
          final (l, _) = _run(v.render, _chirpFrames(t, rate));
          final peaks = [
            for (var k = 0; k < 4; k++) _peak(l, k * period, k * period + 1152),
          ];
          expect(peaks.last, closeTo(full, 0.01 * full), reason: why);
          for (var k = 1; k < 4; k++) {
            expect(
              ratioDb(peaks[k], peaks[k - 1]),
              closeTo(ramp / 3, ramp == 0 ? 1e-4 : 0.3),
              reason: '$why pulse $k',
            );
          }
        }
      }
    });

    test('noiseShare 0.5 adds band noise at a quarter of the carrier '
        'power', () {
      for (final rate in _rates) {
        final t = _cricket(hz: 4500);
        final frames = _chirpFrames(t, rate);
        double chirpsEnergy(double share) {
          final v = _cricketVoice(rate, t, noiseShare: share);
          var e = 0.0;
          for (var c = 0; c < 200; c++) {
            v.begin(0, _level, 1.0);
            final (l, r) = _run(v.render, frames);
            e += _energy(l, 0, frames) + _energy(r, 0, frames);
          }
          return e;
        }

        final measured =
            10 * math.log(chirpsEnergy(0.5) / chirpsEnergy(0)) / math.ln10;
        final expected = 10 * math.log(1.25) / math.ln10;
        expect(measured, closeTo(expected, 1.5), reason: '$rate');
      }
    });

    test('noise differs from chirp to chirp; equal noisePos, equal bytes', () {
      for (final rate in _rates) {
        final t = _cricket(hz: 4500);
        final frames = _chirpFrames(t, rate);
        final a = _cricketVoice(rate, t, noiseShare: 0.5, noisePos: 1234);
        final b = _cricketVoice(rate, t, noiseShare: 0.5, noisePos: 1234);
        a.begin(0, _level, 1.0);
        b.begin(0, _level, 1.0);
        final (a1, _) = _run(a.render, frames);
        final (b1, _) = _run(b.render, frames);
        expect(a1, b1, reason: '$rate');
        a.begin(0, _level, 1.0);
        final (a2, _) = _run(a.render, frames);
        expect(a2, isNot(a1), reason: '$rate');
      }
    });

    test('pan: constant-power channel ratio', () {
      for (final rate in _rates) {
        for (final pan in [-0.9, 0.0, 0.9]) {
          final t = _cricket(pan: pan);
          final v = _cricketVoice(rate, t, noiseShare: 0.1)
            ..begin(0, _level, 1.0);
          final (l, r) = _run(v.render, _chirpFrames(t, rate));
          final expected = Panner.left(pan) / Panner.right(pan);
          expect(
            rms(l) / rms(r),
            closeTo(expected, 0.01 * expected),
            reason: '$rate pan $pan',
          );
        }
      }
    });

    test('endAfterPulse mid pulse 1 completes it and drops the rest', () {
      for (final rate in _rates) {
        final t = _cricket(pulses: 4);
        final n = _pulseLen(t, rate);
        final period = _pulsePeriod(t, rate);
        final endAt = ((period + n ~/ 2) / kBlockFrames).ceil() * kBlockFrames;
        expect(endAt, lessThan(period + n - 1));
        final v = _cricketVoice(rate, t)..begin(0, _level, 1.0);
        final (l, _) = _run(
          v.render,
          _chirpFrames(t, rate) + kBlockFrames,
          before: (s) {
            if (s == endAt) v.endAfterPulse();
          },
        );
        final why = '$rate';
        expect(v.isActive, isFalse, reason: why);
        final runs = _runs(l);
        expect(runs.length, 2, reason: why);
        expect(runs[1], (period + 1, n - 1), reason: why);
        expect(l[period + n - 1].abs(), lessThan(1e-3 * _level), reason: why);
      }
    });

    test('a chirp begun at any offset is the same samples shifted', () {
      for (final rate in _rates) {
        final t = _cricket(pulses: 3, pulseSeconds: 0.01);
        final frames = _chirpFrames(t, rate);
        final (ref, _) = _run(
          (_cricketVoice(rate, t)..begin(0, _level, 1.0)).render,
          frames,
        );
        for (var offset = 0; offset < kBlockFrames; offset++) {
          final v = _cricketVoice(rate, t)..begin(offset, _level, 1.0);
          final (l, _) = _run(v.render, offset + frames);
          for (var i = 0; i < offset; i++) {
            expect(l[i], 0.0, reason: '$rate offset $offset sample $i');
          }
          for (var i = 0; i < frames; i++) {
            if (l[offset + i] != ref[i]) {
              fail('$rate offset $offset sample $i');
            }
          }
        }
      }
    });

    test('no DC over 200 chirps', () {
      for (final rate in _rates) {
        final t = _cricket(hz: 4500, pulseSeconds: 0.01);
        final frames = _chirpFrames(t, rate);
        final v = CricketVoice()..prepare(rate, t, _white(rate), 99);
        var sum = 0.0;
        for (var c = 0; c < 200; c++) {
          v.begin(0, _level, 1.0);
          final (l, _) = _run(v.render, frames);
          for (var i = 0; i < frames; i++) {
            sum += l[i];
          }
        }
        expect((sum / (200 * frames)).abs(), lessThan(1e-4 * _level));
      }
    });

    test('reset silences at once; a later begin works', () {
      for (final rate in _rates) {
        final t = _cricket();
        final frames = _chirpFrames(t, rate);
        final v = _cricketVoice(rate, t)..begin(0, _level, 1.0);
        _run(v.render, kBlockFrames);
        v.reset();
        expect(v.isActive, isFalse);
        final (quiet, _) = _run(v.render, kBlockFrames);
        expect(quiet.every((x) => x == 0.0), isTrue);
        v.begin(0, _level, 1.0);
        final (l, _) = _run(v.render, frames);
        final (ref, _) = _run(
          (_cricketVoice(rate, t)..begin(0, _level, 1.0)).render,
          frames,
        );
        expect(l, ref);
      }
    });
  });

  group('KatydidVoice', () {
    test('burst shape: pulses, spacing, length, zeros', () {
      for (final rate in _rates) {
        for (final duty in [1.0, 0.5, 1e-4]) {
          final t = _katydid(pulseHz: 37);
          const seconds = 0.33;
          const offset = 50;
          final why = '$rate duty $duty';
          final v = _katydidVoice(rate, t, duty: duty)
            ..begin(offset, _level, seconds);
          final end = offset + _burstFrames(t, rate, seconds, duty);
          final (l, r) = _run(
            v.render,
            end + 2 * kBlockFrames,
            before: (s) {
              if (s > 0) expect(v.isActive, s < end, reason: '$why at $s');
            },
          );
          expect(v.isActive, isFalse, reason: why);
          final pulses = _kPulses(t, seconds);
          expect(pulses, 12);
          for (final ch in [l, r]) {
            final runs = _runs(ch);
            expect(runs.length, pulses, reason: why);
            for (var k = 0; k < pulses; k++) {
              expect(runs[k], (
                offset + 1 + k * _kPeriod(t, rate),
                _kLen(t, rate, duty) - 1,
              ), reason: '$why pulse $k');
            }
          }
        }
      }
    });

    test('burst RMS scales with sqrt(duty)', () {
      for (final rate in _rates) {
        final t = _katydid();
        const seconds = 1.0;
        double energy(double duty) {
          final v = _katydidVoice(rate, t, duty: duty);
          final frames = _burstFrames(t, rate, seconds, 1.0);
          var e = 0.0;
          for (var b = 0; b < 20; b++) {
            v.begin(0, _level, seconds);
            final (l, _) = _run(v.render, frames);
            e += _energy(l, 0, frames);
          }
          return e;
        }

        final ratio = math.sqrt(energy(1.0) / energy(0.5));
        expect(ratio, closeTo(math.sqrt2, 0.15 * math.sqrt2), reason: '$rate');
      }
    });

    for (final (hz, q) in [(6000.0, 3.0), (7500.0, 4.5), (9000.0, 6.0)]) {
      test('level and spectrum of a 1.5 s burst at $hz Hz Q $q', () {
        for (final rate in _rates) {
          final t = _katydid(hz: hz, q: q);
          const seconds = 1.5;
          final frames = _burstFrames(t, rate, seconds, 1.0);
          final v = _katydidVoice(rate, t, noisePos: 777)
            ..begin(0, _level, seconds);
          final (l, r) = _run(v.render, frames);
          final why = '$rate';
          final level = math.sqrt(
            (_energy(l, 0, frames) + _energy(r, 0, frames)) / frames,
          );
          expect(
            ratioDb(level, _level * math.sqrt(3 / 8)).abs(),
            lessThanOrEqualTo(1.5),
            reason: why,
          );

          final mono = Float32List(frames);
          for (var i = 0; i < frames; i++) {
            mono[i] = l[i] + r[i];
          }
          final power = _spectrum(mono, 0, frames, 4096);
          var total = 0.0, band = 0.0, low = 0.0;
          for (var k = 0; k < power.length; k++) {
            final f = k * rate / 4096;
            total += power[k];
            if (f >= hz * (1 - 1 / q) && f <= hz * (1 + 1 / q)) {
              band += power[k];
            }
            if (f < hz / 2) low += power[k];
          }
          expect(band / total, greaterThanOrEqualTo(0.6), reason: why);
          expect(low / total, lessThan(0.05), reason: why);
        }
      });
    }

    test('first sample of every pulse is exactly 0', () {
      for (final rate in _rates) {
        final t = _katydid(pulseHz: 61);
        const offset = 9;
        const seconds = 0.5;
        final v = _katydidVoice(rate, t)..begin(offset, _level, seconds);
        final (l, r) = _run(
          v.render,
          offset + _burstFrames(t, rate, seconds, 1.0),
        );
        for (var k = 0; k < _kPulses(t, seconds); k++) {
          final i = offset + k * _kPeriod(t, rate);
          expect(l[i], 0.0, reason: '$rate pulse $k');
          expect(r[i], 0.0, reason: '$rate pulse $k');
          expect(l[i + 1], isNot(0.0), reason: '$rate pulse $k');
        }
      }
    });

    test('endAfterPulse mid pulse completes it and drops the rest', () {
      for (final rate in _rates) {
        final t = _katydid();
        final period = _kPeriod(t, rate);
        final len = _kLen(t, rate, 0.5);
        final endAt =
            ((period + len ~/ 2) / kBlockFrames).ceil() * kBlockFrames;
        expect(endAt, lessThan(period + len - 1));
        final v = _katydidVoice(rate, t, duty: 0.5)..begin(0, _level, 1.0);
        final (l, _) = _run(
          v.render,
          _burstFrames(t, rate, 1.0, 0.5),
          before: (s) {
            if (s == endAt) v.endAfterPulse();
          },
        );
        final why = '$rate';
        expect(v.isActive, isFalse, reason: why);
        final runs = _runs(l);
        expect(runs.length, 2, reason: why);
        expect(runs[1], (period + 1, len - 1), reason: why);
        expect(l[period + len - 1].abs(), lessThan(1e-3 * _level), reason: why);
      }
    });

    test('pan: constant-power channel ratio', () {
      for (final rate in _rates) {
        for (final pan in [-0.9, 0.0, 0.9]) {
          final t = _katydid(pan: pan);
          final v = _katydidVoice(rate, t)..begin(0, _level, 0.3);
          final (l, r) = _run(v.render, _burstFrames(t, rate, 0.3, 1.0));
          final expected = Panner.left(pan) / Panner.right(pan);
          expect(
            rms(l) / rms(r),
            closeTo(expected, 0.01 * expected),
            reason: '$rate pan $pan',
          );
        }
      }
    });

    test('a burst begun at any offset is the same samples shifted', () {
      for (final rate in _rates) {
        final t = _katydid(pulseHz: 80);
        const seconds = 0.05;
        final frames = _burstFrames(t, rate, seconds, 0.6);
        final (ref, _) = _run(
          (_katydidVoice(
            rate,
            t,
            duty: 0.6,
            noisePos: 5,
          )..begin(0, _level, seconds)).render,
          frames,
        );
        for (var offset = 0; offset < kBlockFrames; offset++) {
          final v = _katydidVoice(rate, t, duty: 0.6, noisePos: 5)
            ..begin(offset, _level, seconds);
          final (l, _) = _run(v.render, offset + frames);
          for (var i = 0; i < offset; i++) {
            expect(l[i], 0.0, reason: '$rate offset $offset sample $i');
          }
          for (var i = 0; i < frames; i++) {
            if (l[offset + i] != ref[i]) {
              fail('$rate offset $offset sample $i');
            }
          }
        }
      }
    });

    test('no DC over 200 bursts', () {
      for (final rate in _rates) {
        final t = _katydid(hz: 6000, q: 3);
        const seconds = 0.3;
        final frames = _burstFrames(t, rate, seconds, 1.0);
        final v = KatydidVoice()..prepare(rate, t, _white(rate), 99);
        var sum = 0.0;
        for (var b = 0; b < 200; b++) {
          v.begin(0, _level, seconds);
          final (l, _) = _run(v.render, frames);
          for (var i = 0; i < frames; i++) {
            sum += l[i];
          }
        }
        expect((sum / (200 * frames)).abs(), lessThan(1e-4 * _level));
      }
    });

    test('reset silences at once; a later begin works', () {
      for (final rate in _rates) {
        final t = _katydid();
        const seconds = 0.2;
        final frames = _burstFrames(t, rate, seconds, 1.0);
        final v = _katydidVoice(rate, t)..begin(0, _level, seconds);
        _run(v.render, kBlockFrames);
        v.reset();
        expect(v.isActive, isFalse);
        final (quiet, _) = _run(v.render, kBlockFrames);
        expect(quiet.every((x) => x == 0.0), isTrue);
        v.begin(0, _level, seconds);
        final (l, _) = _run(v.render, frames);
        expect(_runs(l).length, _kPulses(t, seconds));
      }
    });
  });
}
