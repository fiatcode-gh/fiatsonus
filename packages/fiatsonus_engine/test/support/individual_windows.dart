import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fiatsonus_engine/fiatsonus_engine.dart';

/// What one insect does in one 60 s window of a render where it sounds
/// alone (PLAN task 09).
final class IndividualWindow {
  IndividualWindow({
    required this.balance,
    required this.pitchHz,
    required this.medianGapSeconds,
    required this.pauses,
    required this.chirps,
  });

  /// `(ΣR² − ΣL²) / (ΣR² + ΣL²)` over the window.
  final double balance;

  /// The pitch grid frequency with the most Goertzel power over the
  /// window's chirps.
  final double pitchHz;

  /// Median onset-to-onset gap of the window, over gaps of at most 1.9 s.
  final double medianGapSeconds;

  /// Every onset-to-onset gap over 1.9 s that starts in the window, as
  /// (start offset in the window, length) in seconds, rounded to 10 ms.
  final List<(double offset, double length)> pauses;

  /// Onsets in the window.
  final int chirps;

  @override
  String toString() =>
      'balance ${balance.toStringAsFixed(4)}, '
      'pitch ${pitchHz.toStringAsFixed(1)} Hz, '
      'gap ${medianGapSeconds.toStringAsFixed(4)} s, '
      'chirps $chirps, pauses $pauses';
}

const int _chunk = 1024;
const int _firstSecond = 10;
const int _windowSeconds = 60;
const int _windows = 10;

/// Gaps longer than this are pauses, in seconds.
const double _pauseGap = 1.9;

/// Renders [scape] alone through a `Master` of [rate] and [seed] with
/// [params] for [seconds] s, interleaved 16-bit stereo.
Int16List _render(
  Soundscape scape,
  int rate,
  int seed,
  Map<String, double> params,
  int seconds,
) {
  final master = Master(sampleRate: rate, seed: seed)..add(scape);
  params.forEach((id, v) => master.setParam(scape.id, id, v));
  master.start(scape.id);
  final total = seconds * rate;
  final out = Int16List(total * 2);
  for (var at = 0; at < total; at += _chunk) {
    final k = total - at < _chunk ? total - at : _chunk;
    master.render(Int16List.sublistView(out, at * 2, (at + k) * 2), k);
  }
  return out;
}

/// `(ΣR² − ΣL²) / (ΣR² + ΣL²)` over [frames] frames of [out] from [from].
double _balance(Int16List out, int from, int frames) {
  var l = 0.0;
  var r = 0.0;
  for (var i = from; i < from + frames; i++) {
    final a = out[2 * i].toDouble();
    final b = out[2 * i + 1].toDouble();
    l += a * a;
    r += b * b;
  }
  return (r - l) / (r + l);
}

/// Balance of each 60 s window `[10 + 60w, 70 + 60w)` s, w = 0..[windows]-1,
/// of a render of [scape] alone through a `Master` of [rate] and [seed].
List<double> measureBalances(
  Soundscape scape,
  int rate, {
  required int windows,
  int seed = 1,
  Map<String, double> params = const {},
}) {
  final out = _render(
    scape,
    rate,
    seed,
    params,
    _firstSecond + _windowSeconds * windows,
  );
  final frames = _windowSeconds * rate;
  return [
    for (var w = 0; w < windows; w++)
      _balance(out, (_firstSecond + _windowSeconds * w) * rate, frames),
  ];
}

/// Goertzel power at [hz] of the mono sum of frames `[from, to]` of [out].
double _goertzel(Int16List out, int from, int to, double hz, int rate) {
  final coeff = 2 * math.cos(2 * math.pi * hz / rate);
  var s1 = 0.0;
  var s2 = 0.0;
  for (var i = from; i <= to; i++) {
    final s = out[2 * i] + out[2 * i + 1] + coeff * s1 - s2;
    s2 = s1;
    s1 = s;
  }
  return s1 * s1 + s2 * s2 - coeff * s1 * s2;
}

double _median(List<double> values) {
  if (values.isEmpty) return double.nan;
  final sorted = [...values]..sort();
  final mid = sorted.length ~/ 2;
  return sorted.length.isOdd
      ? sorted[mid]
      : (sorted[mid - 1] + sorted[mid]) / 2;
}

double _round10ms(double seconds) => (seconds * 100).round() / 100;

/// Renders [scape] alone through a `Master(sampleRate: rate, seed: seed)`
/// with [params] for 610 s and measures the windows `[10 + 60w, 70 + 60w)` s,
/// w = 0..9, searching the pitch around [nominalHz].
///
/// With `peak` the render's largest magnitude, an onset is the first sample
/// over `0.10·peak` after at least 50 ms in which every sample is under
/// `0.02·peak`; its chirp ends at the last sample over `0.02·peak` before the
/// next such 50 ms.
List<IndividualWindow> measureIndividual(
  Soundscape scape,
  int rate, {
  int seed = 1,
  Map<String, double> params = const {},
  required double nominalHz,
}) {
  final out = _render(
    scape,
    rate,
    seed,
    params,
    _firstSecond + _windowSeconds * _windows,
  );
  final total = out.length ~/ 2;

  var peak = 0;
  for (final v in out) {
    final m = v.abs();
    if (m > peak) peak = m;
  }
  final low = 0.02 * peak;
  final high = 0.10 * peak;
  final quietFrames = (0.050 * rate).round();
  final onsets = <int>[];
  final ends = <int>[];
  var quiet = 0;
  var armed = false;
  var inChirp = false;
  var lastLoud = 0;
  for (var i = 0; i < total; i++) {
    final a = out[2 * i].abs();
    final b = out[2 * i + 1].abs();
    final m = a > b ? a : b;
    if (m < low) {
      quiet++;
      if (quiet >= quietFrames) {
        if (inChirp) {
          ends.add(lastLoud);
          inChirp = false;
        }
        armed = true;
      }
    } else {
      quiet = 0;
      if (armed && m > high) {
        onsets.add(i);
        armed = false;
        inChirp = true;
      }
      if (inChirp) lastLoud = i;
    }
  }
  if (inChirp) ends.add(lastLoud);

  final grid = [for (var n = -12; n <= 12; n++) nominalHz * (1 + 0.0025 * n)];
  final frames = _windowSeconds * rate;
  final windows = <IndividualWindow>[];
  for (var w = 0; w < _windows; w++) {
    final from = (_firstSecond + _windowSeconds * w) * rate;
    final to = from + frames;
    final inside = <int>[
      for (var c = 0; c < onsets.length; c++)
        if (onsets[c] >= from && onsets[c] < to) c,
    ];

    var pitch = double.nan;
    var best = -1.0;
    for (final hz in grid) {
      var power = 0.0;
      for (final c in inside) {
        power += _goertzel(out, onsets[c], ends[c], hz, rate);
      }
      if (power > best) {
        best = power;
        pitch = hz;
      }
    }

    final gaps = <double>[];
    final pauses = <(double, double)>[];
    for (final c in inside) {
      if (c + 1 >= onsets.length) continue;
      final gap = (onsets[c + 1] - onsets[c]) / rate;
      if (gap > _pauseGap) {
        pauses.add((_round10ms((onsets[c] - from) / rate), _round10ms(gap)));
      } else if (onsets[c + 1] < to) {
        gaps.add(gap);
      }
    }

    windows.add(
      IndividualWindow(
        balance: _balance(out, from, frames),
        pitchHz: inside.isEmpty ? double.nan : pitch,
        medianGapSeconds: _median(gaps),
        pauses: pauses,
        chirps: inside.length,
      ),
    );
  }
  return windows;
}

/// Largest allowed distance of a window's balance from the mean balance (P1).
const double _balanceDrift = 0.03;

/// Largest allowed distance of the mean balance from the pan's (P2).
const double _balanceError = 0.02;

/// Largest allowed relative distance of a window's pitch from the median
/// pitch (H1).
const double _pitchDrift = 0.01;

/// Largest allowed relative distance of the median pitch from the insect's
/// (H2).
const double _pitchError = 0.025;

/// Largest allowed relative distance of a window's median gap from the
/// median over windows (T1).
const double _gapDrift = 0.10;

/// Largest allowed relative distance of the median gap from the nominal
/// gap (T2).
const double _gapError = 0.12;

/// Chirp rate scale of Warmth 0.5, `ForestRecipe.chirpRateScale(0.5)`.
const double _warmthScale = 1.05;

/// Fewest pauses allowed over every window (Q1).
const int _minPauses = 5;

/// Smallest allowed span of the pause lengths, in seconds (Q2).
const double _minPauseSpan = 2.0;

bool _samePauses(List<(double, double)> a, List<(double, double)> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Every way [windows] (one insect's, in window order) break the fixed-spot
/// check against that insect's [pan], [hz] and [chirpsPerSecond]; empty when
/// the check passes. Judged at Warmth 0.5 (chirp rate × 1.05). A NaN
/// measure (a window without chirps or gaps) fails its check.
///
/// P1 each window's balance within 0.03 of the mean balance; P2 the mean
/// balance within 0.02 of `sin(pan·π/2)`. H1 each window's pitch within 1 %
/// of the median pitch; H2 the median pitch within 2.5 % of [hz]. T1 each
/// window's median gap within 10 % of the median over windows; T2 that
/// median within 12 % of `1/(chirpsPerSecond·1.05)`. Q1 at least 5 pauses;
/// Q2 no two windows with pauses share one pause list, and the pause
/// lengths span at least 2 s.
List<String> individualViolations(
  List<IndividualWindow> windows, {
  required double pan,
  required double hz,
  required double chirpsPerSecond,
}) {
  final violations = <String>[];

  final balances = [for (final w in windows) w.balance];
  final meanBalance = balances.reduce((a, b) => a + b) / balances.length;
  for (var i = 0; i < windows.length; i++) {
    final d = (balances[i] - meanBalance).abs();
    if (!(d <= _balanceDrift)) {
      violations.add('P1 window $i: balance ${balances[i]}, mean $meanBalance');
    }
  }
  final panBalance = math.sin(pan * math.pi / 2);
  if (!((meanBalance - panBalance).abs() <= _balanceError)) {
    violations.add('P2: mean balance $meanBalance, pan gives $panBalance');
  }

  final pitches = [for (final w in windows) w.pitchHz];
  final medianPitch = _median(pitches);
  for (var i = 0; i < windows.length; i++) {
    if (!((pitches[i] / medianPitch - 1).abs() <= _pitchDrift)) {
      violations.add('H1 window $i: pitch ${pitches[i]}, median $medianPitch');
    }
  }
  if (!((medianPitch / hz - 1).abs() <= _pitchError)) {
    violations.add('H2: median pitch $medianPitch, insect $hz Hz');
  }

  final gaps = [for (final w in windows) w.medianGapSeconds];
  final medianGap = _median(gaps);
  for (var i = 0; i < windows.length; i++) {
    if (!((gaps[i] / medianGap - 1).abs() <= _gapDrift)) {
      violations.add('T1 window $i: gap ${gaps[i]} s, median $medianGap s');
    }
  }
  final nominalGap = 1 / (chirpsPerSecond * _warmthScale);
  if (!((medianGap / nominalGap - 1).abs() <= _gapError)) {
    violations.add('T2: median gap $medianGap s, nominal $nominalGap s');
  }

  final lengths = [
    for (final w in windows)
      for (final p in w.pauses) p.$2,
  ];
  if (lengths.length < _minPauses) {
    violations.add('Q1: ${lengths.length} pauses');
  }
  for (var i = 0; i < windows.length; i++) {
    for (var j = i + 1; j < windows.length; j++) {
      final a = windows[i].pauses;
      if (a.isNotEmpty && _samePauses(a, windows[j].pauses)) {
        violations.add('Q2 windows $i and $j: same pauses $a');
      }
    }
  }
  if (lengths.isNotEmpty) {
    final span =
        lengths.reduce(math.max<double>) - lengths.reduce(math.min<double>);
    if (span < _minPauseSpan) {
      violations.add('Q2: pause lengths span $span s');
    }
  }
  return violations;
}
