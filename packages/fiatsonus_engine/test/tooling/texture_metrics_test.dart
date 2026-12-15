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

/// Mono samples of a 200 Hz sine, [frames] frames of [frameSamples] (a whole
/// number of periods, so each frame starts on a zero crossing) whose frame
/// `k` has peak `peak(k)`.
List<double> _framedSine(
  int frames,
  int frameSamples,
  double Function(int k) peak,
) {
  final w = 2 * math.pi * 200 / _rate;
  return [
    for (var i = 0; i < frames * frameSamples; i++)
      peak(i ~/ frameSamples) * math.sin(w * i),
  ];
}

/// Adds a 4 kHz tone at peak 0.5, [samples] long from [start], to [mono].
void _addBurst(List<double> mono, int start, int samples) {
  final w = 2 * math.pi * 4000 / _rate;
  for (var i = 0; i < samples; i++) {
    mono[start + i] += 0.5 * math.sin(w * i);
  }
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

    test('a frame 9.1 dB under its block mean is no gap, 11.6 dB under is', () {
      // Per 100-frame block: 90 frames at full peak, 5 at a third (9.1 dB
      // under the block's power mean) and 5 at a quarter (11.6 dB under).
      final mono = _framedSine(1000, 480, (k) {
        final j = k % 100;
        if (j >= 10 && j < 15) return 0.1 / 3;
        if (j >= 20 && j < 25) return 0.1 / 4;
        return 0.1;
      });
      expect(_measure(_stereo(mono)).gapShare, 0.05);
    });
  });

  group('cracks and pops', () {
    List<double> background() => _sine(200, 0.01, 10);

    test('19 short 4 kHz bursts read as 19 cracks and 19 pops', () {
      final mono = background();
      for (var k = 0; k < 19; k++) {
        _addBurst(mono, ((0.75 + 0.5 * k) * _rate).round(), 96);
      }
      final m = _measure(_stereo(mono));
      expect(m.cracksPerSecond, closeTo(19 / 9.8, 1e-6));
      expect(m.popsPerSecond, closeTo(19 / 9.5, 1e-6));
    });

    test('a crack 24 frames after the last is refractory, 25 after counts', () {
      // Each 1 ms burst sits mid-frame, so the high-pass rings out inside its
      // own 2 ms frame. Pairs 25 frames apart give two cracks, 24 apart one.
      final mono = background();
      for (var k = 0; k < 10; k++) {
        final start = ((0.75 + 0.5 * k) * _rate).round() + 24;
        final gap = k.isEven ? 25 : 24;
        _addBurst(mono, start, 48);
        _addBurst(mono, start + gap * 96, 48);
      }
      expect(_measure(_stereo(mono)).cracksPerSecond, closeTo(15 / 9.8, 1e-9));
    });

    test('a pop 9 frames after the last is refractory, 10 after counts', () {
      final mono = background();
      for (var k = 0; k < 10; k++) {
        final start = ((0.75 + 0.5 * k) * _rate).round();
        final gap = k.isEven ? 10 : 9;
        _addBurst(mono, start, 240);
        _addBurst(mono, start + gap * 240, 240);
      }
      expect(_measure(_stereo(mono)).popsPerSecond, closeTo(15 / 9.5, 1e-9));
    });

    test('pops compare against the upper median of the previous 100', () {
      // 5 ms frames alternate 0.01 and 0.03 peak (9.5 dB apart), so every
      // window of 100 holds 50 of each and its upper median is the louder
      // level. Probes replace a louder frame every 100: 0.1 (10.5 dB above
      // the upper median) pops, 0.09 (9.5 dB above it, 19 dB above the
      // lower one) does not, so the threshold is pinned from both sides.
      final mono = _framedSine(2000, 240, (k) {
        if (k >= 151 && (k - 151) % 100 == 0) {
          return (k - 151) % 200 == 0 ? 0.1 : 0.09;
        }
        return k.isEven ? 0.01 : 0.03;
      });
      expect(_measure(_stereo(mono)).popsPerSecond, closeTo(10 / 9.5, 1e-9));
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

    List<double> withLoudFrames(int count) => _framedSine(
      2000,
      240,
      (k) => k % 100 == 50 && k ~/ 100 < count ? 0.5 : 0.05,
    );

    test('1 % of 5 ms frames 20 dB louder read 20', () {
      expect(
        _measure(_stereo(withLoudFrames(20))).crest99Db,
        closeTo(20.0, 0.01),
      );
    });

    test('0.95 % of 5 ms frames 20 dB louder read 0', () {
      expect(
        _measure(_stereo(withLoudFrames(19))).crest99Db,
        closeTo(0.0, 0.01),
      );
    });

    test('digital silence sits at -120 dB', () {
      // 6 s of silence then 4 s of a 0.5 peak sine: the median 5 ms frame is
      // silent, the 99th percentile one is the sine at 10·log10(0.125).
      final mono = _framedSine(2000, 240, (k) => k < 1200 ? 0.0 : 0.5);
      expect(
        _measure(_stereo(mono)).crest99Db,
        closeTo(10 * math.log(0.125) / math.ln10 + 120, 0.01),
      );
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
