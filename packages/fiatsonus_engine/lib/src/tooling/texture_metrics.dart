import 'dart:math' as math;
import 'dart:typed_data';

import '../primitives/biquad.dart';
import 'analysis.dart';

/// Texture of a stretch of audio: loudness, spectral balance and the
/// short-time events that make a texture read as gappy, crackly or popping.
final class TextureMetrics {
  const TextureMetrics({
    required this.lufs,
    required this.phoneLufs,
    required this.belowShare,
    required this.aboveShare,
    required this.gapShare,
    required this.cracksPerSecond,
    required this.popsPerSecond,
    required this.crest99Db,
  });

  /// Ungated BS.1770 loudness ([LoudnessMeter]).
  final double lufs;

  /// Loudness behind a phone-speaker high-pass ([PhoneLoudnessMeter]).
  final double phoneLufs;

  /// Share of the energy below the low corner: one minus the share a
  /// cascaded high-pass at that corner keeps.
  final double belowShare;

  /// Share of the energy a cascaded high-pass at the high corner keeps.
  final double aboveShare;

  /// Share of 10 ms frames more than 10 dB below the power mean of their
  /// 1 s block.
  final double gapShare;

  /// 2 ms frames per second whose high-passed level exceeds the median
  /// full-band level of the previous 100 frames (refractory 25 frames).
  final double cracksPerSecond;

  /// 5 ms frames per second more than 10 dB above the median of the
  /// previous 100 frames (refractory 10 frames).
  final double popsPerSecond;

  /// 99th percentile of the 5 ms frame levels minus their median, in dB.
  final double crest99Db;
}

/// Measures frames [from] to [to] (exclusive) of 16-bit interleaved stereo
/// [interleaved] at [sampleRate]; [lowHz] and [highHz] are the corners of
/// [TextureMetrics.belowShare] and [TextureMetrics.aboveShare] (the latter
/// also high-passes the crack detector).
///
/// Throws [ArgumentError] when the window falls outside the input or is
/// shorter than 2 s.
TextureMetrics measureTexture(
  Int16List interleaved,
  int sampleRate,
  int from,
  int to, {
  double lowHz = 500,
  double highHz = 2000,
}) {
  if (from < 0) throw ArgumentError.value(from, 'from', 'must be >= 0');
  if (to > interleaved.length ~/ 2) {
    throw ArgumentError.value(to, 'to', 'is past the end of the input');
  }
  if (to - from < 2 * sampleRate) {
    throw ArgumentError('the window [$from, $to) is shorter than 2 s');
  }
  final n = to - from;
  final x = Float32List(n);
  for (var i = 0; i < n; i++) {
    final f = from + i;
    x[i] = (interleaved[2 * f] + interleaved[2 * f + 1]) / 65536.0;
  }
  final h = _highPass(x, sampleRate, highHz);
  final hLow = _highPass(x, sampleRate, lowHz);
  final e = _energy(x), eHigh = _energy(h), eLow = _energy(hLow);

  final len2 = _frameLength(sampleRate, 2);
  final len5 = _frameLength(sampleRate, 5);
  final len10 = _frameLength(sampleRate, 10);
  final f2 = _levels(x, len2), fh2 = _levels(h, len2);
  final f5 = _levels(x, len5);
  final f10 = _levels(x, len10);

  final window = List<double>.filled(_look, 0.0);
  var cracks = 0, last = -1000;
  for (var i = _look; i < f2.length; i++) {
    if (i - last < 25) continue;
    if (fh2[i] > _median(f2, i, window)) {
      cracks++;
      last = i;
    }
  }
  var pops = 0;
  last = -1000;
  for (var i = _look; i < f5.length; i++) {
    if (i - last < 10) continue;
    if (f5[i] > _median(f5, i, window) + 10) {
      pops++;
      last = i;
    }
  }

  var gaps = 0;
  for (var b = 0; b + 100 <= f10.length; b += 100) {
    var p = 0.0;
    for (var i = b; i < b + 100; i++) {
      p += math.pow(10, f10[i] / 10);
    }
    final mean = 10 * math.log(p / 100) / math.ln10;
    for (var i = b; i < b + 100; i++) {
      if (f10[i] < mean - 10) gaps++;
    }
  }

  final sorted5 = Float64List.fromList(f5)..sort();
  final view = Int16List.sublistView(interleaved, from * 2, to * 2);
  return TextureMetrics(
    lufs: (LoudnessMeter(sampleRate)..add(view, n)).lufs,
    phoneLufs: (PhoneLoudnessMeter(sampleRate)..add(view, n)).lufs,
    belowShare: e == 0 ? 0.0 : 1 - eLow / e,
    aboveShare: e == 0 ? 0.0 : eHigh / e,
    gapShare: gaps / f10.length,
    cracksPerSecond: cracks / ((f2.length - _look) * len2 / sampleRate),
    popsPerSecond: pops / ((f5.length - _look) * len5 / sampleRate),
    crest99Db:
        sorted5[(sorted5.length * 0.99).floor()] - sorted5[sorted5.length ~/ 2],
  );
}

/// Frames of history the crack and pop detectors compare against.
const _look = 100;

int _frameLength(int sampleRate, int ms) => (sampleRate * ms / 1000).round();

/// [x] through two cascaded Q 0.7071 high-passes at [hz], float32 storage.
Float32List _highPass(Float32List x, int sampleRate, double hz) {
  final out = Float32List.fromList(x);
  for (var k = 0; k < 2; k++) {
    (Biquad()
          ..prepare(sampleRate)
          ..set(BiquadType.highPass, hz, 0.7071))
        .processMono(out, 0, out.length);
  }
  return out;
}

double _energy(Float32List x) {
  var sum = 0.0;
  for (var i = 0; i < x.length; i++) {
    sum += x[i] * x[i];
  }
  return sum;
}

/// Level in dB of each whole [len]-sample frame of [x].
Float64List _levels(Float32List x, int len) {
  final out = Float64List(x.length ~/ len);
  for (var k = 0; k < out.length; k++) {
    var e = 0.0;
    for (var j = k * len; j < (k + 1) * len; j++) {
      e += x[j] * x[j];
    }
    out[k] = 10 * math.log(e / len + 1e-12) / math.ln10;
  }
  return out;
}

/// Upper median of the [_look] levels before index [i], sorted in [scratch].
double _median(Float64List levels, int i, List<double> scratch) {
  scratch.setRange(0, _look, levels, i - _look);
  scratch.sort();
  return scratch[_look ~/ 2];
}
