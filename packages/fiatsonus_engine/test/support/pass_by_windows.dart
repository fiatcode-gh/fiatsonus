import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fiatsonus_engine/fiatsonus_engine.dart';

/// What one pass-by of a road solo does (PLAN section 3.5).
final class PassBy {
  PassBy({
    required this.start,
    required this.end,
    required this.levelDb,
    required this.balance,
    required this.wholeBalance,
    required this.earlyHz,
    required this.lateHz,
  });

  /// First and one-past-last frame of the pass-by.
  final int start, end;

  /// `10·log10` of the mean `L² + R²` of each of 8 equal segments.
  final List<double> levelDb;

  /// `(ΣR² − ΣL²) / (ΣR² + ΣL²)` of each of 8 equal segments.
  final List<double> balance;

  /// The same balance over the whole pass-by.
  final double wholeBalance;

  /// Zero crossings of `L + R` per second, halved, over the first and the
  /// last third.
  final double earlyHz, lateHz;

  /// Length in frames.
  int get frames => end - start;

  /// Level of the loudest segment, dB.
  double get peakDb => levelDb.reduce(math.max<double>);

  @override
  String toString() =>
      'frames $start..$end, '
      'levels ${levelDb.map((v) => v.toStringAsFixed(1)).toList()}, '
      'balances ${balance.map((v) => v.toStringAsFixed(2)).toList()}, '
      'whole ${wholeBalance.toStringAsFixed(3)}, '
      'early ${earlyHz.toStringAsFixed(1)} Hz, late ${lateHz.toStringAsFixed(1)} Hz';
}

const int _segments = 8;

/// Zero crossings of `L + R` per second, halved, over frames
/// `[from, to)` of [stereo].
double _crossingHz(Int16List stereo, int rate, int from, int to) {
  var crossings = 0;
  var wasUp = stereo[2 * from] + stereo[2 * from + 1] >= 0;
  for (var i = from + 1; i < to; i++) {
    final up = stereo[2 * i] + stereo[2 * i + 1] >= 0;
    if (up != wasUp) crossings++;
    wasUp = up;
  }
  return crossings / ((to - from) / rate) / 2;
}

/// Measures frames `[start, end)` of [stereo] (interleaved 16-bit) as one
/// pass-by.
PassBy measure(Int16List stereo, int rate, int start, int end) {
  final n = end - start;
  final levelDb = <double>[];
  final balance = <double>[];
  var wholeL = 0.0;
  var wholeR = 0.0;
  for (var s = 0; s < _segments; s++) {
    final from = start + n * s ~/ _segments;
    final to = start + n * (s + 1) ~/ _segments;
    var l = 0.0;
    var r = 0.0;
    for (var i = from; i < to; i++) {
      final a = stereo[2 * i].toDouble();
      final b = stereo[2 * i + 1].toDouble();
      l += a * a;
      r += b * b;
    }
    levelDb.add(10 * math.log((l + r) / (to - from)) / math.ln10);
    balance.add((r - l) / (r + l));
    wholeL += l;
    wholeR += r;
  }
  final third = n ~/ 3;
  return PassBy(
    start: start,
    end: end,
    levelDb: levelDb,
    balance: balance,
    wholeBalance: (wholeR - wholeL) / (wholeR + wholeL),
    earlyHz: _crossingHz(stereo, rate, start, start + third),
    lateHz: _crossingHz(stereo, rate, end - third, end),
  );
}

/// The pass-bys of a road solo [stereo] (interleaved 16-bit) of [rate].
///
/// 50 ms frames, each the largest magnitude of both channels; threshold 5 %
/// of the render's peak. A pass-by starts at the first frame above the
/// threshold after 10 s and ends before the first run of 10 frames under
/// it. Pass-bys shorter than 1 s or cut by either end of the measured span
/// (already sounding at 10 s, or still sounding at the end) are dropped.
List<PassBy> passBys(Int16List stereo, int rate) {
  final frameLength = (0.050 * rate).round();
  final count = stereo.length ~/ 2 ~/ frameLength;
  final envelope = Int32List(count);
  var peak = 0;
  for (var f = 0; f < count; f++) {
    var m = 0;
    for (var i = 2 * f * frameLength; i < 2 * (f + 1) * frameLength; i++) {
      final v = stereo[i].abs();
      if (v > m) m = v;
    }
    envelope[f] = m;
    if (m > peak) peak = m;
  }
  final threshold = 0.05 * peak;
  const quietRun = 10;
  final first = (10 * rate + frameLength - 1) ~/ frameLength;

  /// The first frame of the first run of [quietRun] frames under the
  /// threshold at or after [from]; -1 when the render ends first.
  int quietFrom(int from) {
    var quiet = 0;
    for (var f = from; f < count; f++) {
      if (envelope[f] < threshold) {
        if (++quiet == quietRun) return f - quietRun + 1;
      } else {
        quiet = 0;
      }
    }
    return -1;
  }

  final result = <PassBy>[];
  var f = first;
  if (envelope[f] > threshold) {
    final q = quietFrom(f);
    if (q < 0) return result;
    f = q + quietRun;
  }
  while (f < count) {
    if (envelope[f] <= threshold) {
      f++;
      continue;
    }
    final end = quietFrom(f);
    if (end < 0) break;
    if ((end - f) * frameLength >= rate) {
      result.add(measure(stereo, rate, f * frameLength, end * frameLength));
    }
    f = end + quietRun;
  }
  return result;
}

double _median(Iterable<double> values) {
  final sorted = [...values]..sort();
  final mid = sorted.length ~/ 2;
  return sorted.length.isOdd
      ? sorted[mid]
      : (sorted[mid - 1] + sorted[mid]) / 2;
}

/// Median of [values].
double medianOf(Iterable<double> values) => _median(values);

String _db(double v) => v.toStringAsFixed(1);
String _f(double v) => v.toStringAsFixed(3);

/// Null when [parts] is empty, else its parts on one line.
String? _problem(List<String> parts) => parts.isEmpty ? null : parts.join('; ');

/// E: null when [p] rises to its middle and falls away from it. E1 the
/// loudest of the 8 segments is the 4th or 5th; E2 the 1st and 8th are at
/// least 8 dB under it; E3 segments 1→4 rise and 5→8 fall, each step with
/// 1 dB slack. A problem names every part that fails.
String? judgeEnvelope(PassBy p) {
  final l = p.levelDb;
  final top = p.peakDb;
  final loudest = l.indexOf(top);
  final parts = <String>[];
  if (loudest != 3 && loudest != 4) {
    parts.add('E1 loudest segment ${loudest + 1} of ${l.map(_db).toList()}');
  }
  if (top - l.first < 8 || top - l.last < 8) {
    parts.add(
      'E2 outer segments ${_db(top - l.first)} and '
      '${_db(top - l.last)} dB under the loudest, need 8',
    );
  }
  for (var s = 0; s < 7; s++) {
    final step = s < 3 ? l[s] - l[s + 1] : l[s + 1] - l[s];
    if (s != 3 && step > 1) {
      parts.add(
        'E3 segment ${s + 2} ${s < 3 ? 'falls' : 'rises'} ${_db(step)} dB '
        '${s < 3 ? 'before' : 'after'} the middle',
      );
      break;
    }
  }
  return _problem(parts);
}

/// A: null when the pass-bys of one [road] keep its place. A1 every
/// pass-by's whole balance within 0.08 of the road's median; A2 the median
/// within 0.06 of [expected]. A problem names every part that fails.
String? judgeBalance(List<PassBy> road, double expected) {
  final median = _median(road.map((p) => p.wholeBalance));
  final parts = <String>[];
  for (var i = 0; i < road.length; i++) {
    final d = (road[i].wholeBalance - median).abs();
    if (d > 0.08) {
      parts.add(
        'A1 pass-by $i balance ${_f(road[i].wholeBalance)} is '
        '${_f(d)} from the median ${_f(median)}',
      );
      break;
    }
  }
  final d = (median - expected).abs();
  if (d > 0.06) {
    parts.add(
      'A2 median balance ${_f(median)} is ${_f(d)} from ${_f(expected)}',
    );
  }
  return _problem(parts);
}

/// W: null when the pass-bys of one [road] sweep across it. W1 each
/// pass-by's 8 balances move one way, each step with 0.12 slack; W2 its
/// span `|balance[7] − balance[0]|` is at least 0.6 and within 0.2 of the
/// road's median span; W3 both directions occur. A problem names every
/// part that fails, each at its first pass-by.
String? judgeSweep(List<PassBy> road) {
  final spans = [
    for (final p in road) (p.balance.last - p.balance.first).abs(),
  ];
  final median = _median(spans);
  String? turn;
  String? span;
  var rising = 0;
  var falling = 0;
  for (var i = 0; i < road.length; i++) {
    final b = road[i].balance;
    final way = b.last >= b.first ? 1.0 : -1.0;
    if (way > 0) {
      rising++;
    } else {
      falling++;
    }
    for (var s = 0; s < b.length - 1 && turn == null; s++) {
      if ((b[s + 1] - b[s]) * way < -0.12) {
        turn =
            'W1 pass-by $i turns back ${_f((b[s + 1] - b[s]).abs())} '
            'at segment ${s + 2}: ${b.map(_f).toList()}';
      }
    }
    if (span == null && (spans[i] < 0.6 || (spans[i] - median).abs() > 0.2)) {
      span = 'W2 pass-by $i span ${_f(spans[i])}, road median ${_f(median)}';
    }
  }
  return _problem([
    ?turn,
    ?span,
    if (rising == 0 || falling == 0)
      'W3 $rising pass-bys rise and $falling fall',
  ]);
}

/// H: null when the pass-bys of one [road] fall in pitch. H1 the median of
/// `earlyHz / lateHz` within 1.01..1.10; H2 at least 70 % of the ratios
/// above 1. A problem names every part that fails.
String? judgePitch(List<PassBy> road) {
  final ratios = [for (final p in road) p.earlyHz / p.lateHz];
  final median = _median(ratios);
  final share = ratios.where((r) => r > 1).length / ratios.length;
  return _problem([
    if (median < 1.01 || median > 1.10)
      'H1 median early/late ratio ${median.toStringAsFixed(4)} outside 1.01..1.10',
    if (share < 0.7)
      'H2 ${(100 * share).toStringAsFixed(0)} % of the ratios above 1, '
          'need 70 %',
  ]);
}

/// D: null when the median peak level (the loudest segment, dB) of every
/// pair of [roads] differs by their [gains]' ratio `20·log10(a/b)` within
/// 2 dB.
String? judgeLevels(List<List<PassBy>> roads, List<double> gains) {
  final peaks = [for (final r in roads) _median(r.map((p) => p.peakDb))];
  for (var a = 0; a < roads.length; a++) {
    for (var b = a + 1; b < roads.length; b++) {
      final measured = peaks[a] - peaks[b];
      final expected = 20 * math.log(gains[a] / gains[b]) / math.ln10;
      if ((measured - expected).abs() > 2) {
        return 'D roads $a and $b differ by ${_db(measured)} dB, '
            'gains give ${_db(expected)} dB';
      }
    }
  }
  return null;
}

/// The balance a whole pass-by on a road at [metres] and [angle] has: the
/// `bell²`-weighted mean of `sin(panAt(u)·π/2)` over 2000 points of `u` in
/// −1..1. The bell is even, so the direction does not matter.
double expectedBalance(double metres, double angle) {
  const points = 2000;
  var sum = 0.0;
  var weight = 0.0;
  for (var i = 0; i < points; i++) {
    final u = -1 + 2 * (i + 0.5) / points;
    final g = CityRecipe.bell(u);
    final w = g * g;
    sum += w * math.sin(CityRecipe.panAt(u, metres, angle, 1) * math.pi / 2);
    weight += w;
  }
  return sum / weight;
}
