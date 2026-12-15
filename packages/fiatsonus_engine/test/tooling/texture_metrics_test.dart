import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fiatsonus_engine/offline.dart';
import 'package:fiatsonus_engine/src/primitives/rng.dart';
import 'package:test/test.dart';

const _rate = 48000;

/// Mono samples (full scale ±1) of a sine at [hz] with [peak], [seconds] long.
Float64List _sine(double hz, double peak, double seconds) {
  final out = Float64List((_rate * seconds).round());
  final w = 2 * math.pi * hz / _rate;
  for (var i = 0; i < out.length; i++) {
    out[i] = peak * math.sin(w * i);
  }
  return out;
}

/// [mono] (full scale ±1) on both channels of 16-bit interleaved stereo.
Int16List _stereo(List<double> mono) {
  final out = Int16List(mono.length * 2);
  for (var i = 0; i < mono.length; i++) {
    final s = (mono[i] * 32767).round();
    out[2 * i] = s;
    out[2 * i + 1] = s;
  }
  return out;
}

TextureMetrics _measure(Int16List data) =>
    measureTexture(data, _rate, 0, data.length ~/ 2);

/// White noise in ±[amplitude] LSB, 10 s, identical channels; when [gated],
/// the last 100 ms of each second are silent.
Int16List _noise(int amplitude, {required bool gated}) {
  final rng = Rng(7);
  final out = Int16List(10 * _rate * 2);
  for (var i = 0; i < out.length ~/ 2; i++) {
    final s = rng.range(-amplitude.toDouble(), amplitude.toDouble()).round();
    final muted = gated && i % _rate >= _rate - _rate ~/ 10;
    out[2 * i] = muted ? 0 : s;
    out[2 * i + 1] = muted ? 0 : s;
  }
  return out;
}

void main() {
  group('shares', () {
    test('200 Hz sits below 500 Hz', () {
      final m = _measure(_stereo(_sine(200, 0.5, 10)));
      expect(m.belowShare, greaterThan(0.999));
      expect(m.aboveShare, lessThan(1e-6));
    });

    test('1 kHz splits as the two high-passes predict', () {
      final m = _measure(_stereo(_sine(1000, 0.5, 10)));
      expect(m.belowShare, closeTo(0.1138, 0.002));
      expect(m.aboveShare, closeTo(0.00335, 0.0003));
    });

    test('8 kHz sits above 2 kHz', () {
      final m = _measure(_stereo(_sine(8000, 0.5, 10)));
      expect(m.aboveShare, greaterThan(0.99));
      expect(m.belowShare, lessThan(0.001));
    });
  });

  test('frames outside [from, to) do not count', () {
    final data = _stereo([..._sine(8000, 0.5, 2), ..._sine(200, 0.5, 10)]);
    const from = 2 * _rate;
    final to = data.length ~/ 2;
    final m = measureTexture(data, _rate, from, to);
    expect(m.belowShare, greaterThan(0.999));
    expect(m.aboveShare, lessThan(1e-6));
    final window = Int16List.sublistView(data, from * 2, to * 2);
    expect(m.lufs, (LoudnessMeter(_rate)..add(window, to - from)).lufs);
  });

  group('gapShare', () {
    test('100 ms of silence per second reads 0.100', () {
      expect(
        _measure(_noise(3277, gated: true)).gapShare,
        closeTo(0.100, 0.001),
      );
    });

    test('steady noise reads 0', () {
      expect(_measure(_noise(3277, gated: false)).gapShare, 0.0);
    });
  });

  group('cracks and pops', () {
    List<double> background() => _sine(200, 0.01, 10);

    test('19 short 4 kHz bursts read as 19 cracks and 19 pops', () {
      final mono = background();
      final w = 2 * math.pi * 4000 / _rate;
      for (var k = 0; k < 19; k++) {
        final start = ((0.75 + 0.5 * k) * _rate).round();
        for (var i = 0; i < 96; i++) {
          mono[start + i] += 0.5 * math.sin(w * i);
        }
      }
      final m = _measure(_stereo(mono));
      expect(m.cracksPerSecond, closeTo(19 / 9.8, 1e-6));
      expect(m.popsPerSecond, closeTo(19 / 9.5, 1e-6));
    });

    test('the quiet background alone reads 0', () {
      final m = _measure(_stereo(background()));
      expect(m.cracksPerSecond, 0.0);
      expect(m.popsPerSecond, 0.0);
    });
  });

  group('crest99Db', () {
    test('a steady sine reads 0', () {
      expect(
        _measure(_stereo(_sine(200, 0.05, 10))).crest99Db,
        closeTo(0.0, 0.01),
      );
    });

    test('2 % of 5 ms frames 20 dB louder read 20', () {
      final mono = _sine(200, 0.05, 10);
      for (var k = 0; k < 40; k++) {
        final start = (25 + 50 * k) * 240;
        for (var i = start; i < start + 240; i++) {
          mono[i] *= 10;
        }
      }
      expect(_measure(_stereo(mono)).crest99Db, closeTo(20.0, 0.01));
    });
  });

  test('silence reads 0 everywhere and -infinity loudness', () {
    final m = _measure(Int16List(10 * _rate * 2));
    expect(m.belowShare, 0.0);
    expect(m.aboveShare, 0.0);
    expect(m.gapShare, 0.0);
    expect(m.cracksPerSecond, 0.0);
    expect(m.popsPerSecond, 0.0);
    expect(m.crest99Db, 0.0);
    expect(m.lufs, double.negativeInfinity);
    expect(m.phoneLufs, double.negativeInfinity);
  });

  group('arguments', () {
    final data = Int16List(10 * _rate * 2);

    test('a window under 2 s throws', () {
      expect(
        () => measureTexture(data, _rate, 0, (1.9 * _rate).round()),
        throwsArgumentError,
      );
    });

    test('a negative from throws', () {
      expect(
        () => measureTexture(data, _rate, -1, _rate * 5),
        throwsArgumentError,
      );
    });

    test('a to past the end throws', () {
      expect(
        () => measureTexture(data, _rate, 0, 10 * _rate + 1),
        throwsArgumentError,
      );
    });
  });
}
