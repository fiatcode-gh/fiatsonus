import 'dart:typed_data';

import 'package:fiatsonus_engine/fiatsonus_engine.dart';
import 'package:fiatsonus_engine/offline.dart';

/// Loudness and balance of one render in five 30 s windows (PLAN K6 M3).
final class SpotWindows {
  SpotWindows(this.lufs, this.balance);

  /// Loudness of each window in LUFS.
  final List<double> lufs;

  /// `(ΣR² − ΣL²) / (ΣR² + ΣL²)` of each window.
  final List<double> balance;

  /// Largest minus smallest window loudness, in LU.
  double get spread {
    var lo = lufs.first;
    var hi = lufs.first;
    for (final v in lufs) {
      if (v < lo) lo = v;
      if (v > hi) hi = v;
    }
    return hi - lo;
  }
}

const int _seconds = 160;
const int _windows = 5;
const int _windowSeconds = 30;
const int _firstSecond = 10;
const int _chunk = 1024;

/// Renders [scape] alone through a `Master` of [rate] and [seed] with
/// [params] for 160 s and measures the windows `[10 + 30w, 40 + 30w)` s.
SpotWindows measureSpot(
  Soundscape scape,
  int rate, {
  int seed = 1,
  Map<String, double> params = const {},
}) {
  final master = Master(sampleRate: rate, seed: seed)..add(scape);
  params.forEach((id, v) => master.setParam(scape.id, id, v));
  master.start(scape.id);
  final total = _seconds * rate;
  final out = Int16List(total * 2);
  for (var at = 0; at < total; at += _chunk) {
    final k = total - at < _chunk ? total - at : _chunk;
    master.render(Int16List.sublistView(out, at * 2, (at + k) * 2), k);
  }
  final lufs = <double>[];
  final balance = <double>[];
  final frames = _windowSeconds * rate;
  for (var w = 0; w < _windows; w++) {
    final from = (_firstSecond + _windowSeconds * w) * rate;
    final window = Int16List.sublistView(out, from * 2, (from + frames) * 2);
    lufs.add((LoudnessMeter(rate)..add(window, frames)).lufs);
    var l = 0.0;
    var r = 0.0;
    for (var i = 0; i < frames; i++) {
      final a = window[2 * i].toDouble();
      final b = window[2 * i + 1].toDouble();
      l += a * a;
      r += b * b;
    }
    balance.add((r - l) / (r + l));
  }
  return SpotWindows(lufs, balance);
}
