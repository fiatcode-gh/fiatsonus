import 'dart:typed_data';

import '../../primitives/dsp_math.dart';
import '../../primitives/rng.dart';
import 'stream_recipe.dart';

/// The fixed places of a stream (PLAN D4): 6–10 spots per seed, each with a
/// pan, an activity (share of the grains), a distance and the gain it gives,
/// and a pitch position. Refilled by [draw]; never allocates after
/// construction.
final class StreamSpots {
  static const int minCount = 6;
  static const int maxCount = 10;

  static const double _panSpan = 0.9;
  static const double _activityBase = 0.2;
  static const double _activityRatio = 5;
  static const double _nearMetres = 2;
  static const double _farMetres = 6;

  final Float64List _pan = Float64List(maxCount);
  final Float64List _activity = Float64List(maxCount);
  final Float64List _distance = Float64List(maxCount);
  final Float64List _gain = Float64List(maxCount);
  final Float64List _pitch = Float64List(maxCount);

  /// Normalised running sum of activity.
  final Float64List _cum = Float64List(maxCount);
  final Int32List _perm = Int32List(maxCount);
  int _count = 0;
  double _total = 0.0;

  /// Number of spots; 0 before the first [draw].
  int get count => _count;

  /// Pan of spot [i] in −0.9..0.9.
  double pan(int i) => _pan[i];

  /// Relative grain rate of spot [i].
  double activity(int i) => _activity[i];

  /// Share of the grains at spot [i]: its activity over the total; the
  /// shares of the spots sum to 1.
  double share(int i) => _activity[i] / _total;

  /// Distance of spot [i] in metres, 2..6.
  double distance(int i) => _distance[i];

  /// Grain gain of spot [i].
  double gain(int i) => _gain[i];

  /// Pitch position of spot [i] in 0..1.
  double pitch(int i) => _pitch[i];

  /// Draws a new set of spots from [rng], in the fixed order of PLAN D4.
  void draw(Rng rng) {
    final n = minCount + rng.nextU32() % (maxCount - minCount + 1);
    _count = n;
    _shuffle(rng, n);
    for (var s = 0; s < n; s++) {
      _pan[s] = -_panSpan + 2 * _panSpan * _stratum(rng, s, n);
    }
    _shuffle(rng, n);
    var total = 0.0;
    for (var s = 0; s < n; s++) {
      final a = _activityBase * powD(_activityRatio, _stratum(rng, s, n));
      _activity[s] = a;
      total += a;
      final d =
          _nearMetres +
          (_farMetres - _nearMetres) * (n - 1 - _perm[s]) / (n - 1);
      _distance[s] = d;
      _gain[s] = StreamRecipe.spotGain(d);
    }
    _shuffle(rng, n);
    for (var s = 0; s < n; s++) {
      _pitch[s] = _stratum(rng, s, n);
    }
    _total = total;
    var run = 0.0;
    for (var s = 0; s < n; s++) {
      run += _activity[s];
      _cum[s] = run / total;
    }
  }

  /// Spot for a uniform [r] in 0..1, chosen in proportion to activity.
  int pick(double r) {
    final last = _count - 1;
    for (var s = 0; s < last; s++) {
      if (r < _cum[s]) return s;
    }
    return last;
  }

  /// Position of spot [s] inside its stratum of the current permutation.
  double _stratum(Rng rng, int s, int n) =>
      (_perm[s] + rng.range(0.25, 0.75)) / n;

  /// Fisher–Yates permutation of 0..n−1 into [_perm].
  void _shuffle(Rng rng, int n) {
    for (var i = 0; i < n; i++) {
      _perm[i] = i;
    }
    for (var i = n - 1; i >= 1; i--) {
      final j = rng.nextU32() % (i + 1);
      final t = _perm[i];
      _perm[i] = _perm[j];
      _perm[j] = t;
    }
  }
}
