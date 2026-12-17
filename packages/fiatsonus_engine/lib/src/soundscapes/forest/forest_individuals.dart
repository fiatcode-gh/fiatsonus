import '../../primitives/dsp_math.dart';
import '../../primitives/rng.dart';
import 'forest_recipe.dart';

/// The fixed traits of one cricket.
final class CricketTraits {
  /// Pan in −[ForestRecipe.panWidth]..[ForestRecipe.panWidth].
  final double pan;

  /// Distance in metres.
  final double metres;

  /// Carrier frequency in Hz.
  final double hz;

  /// Own chirp rate in chirps per second, before drift and Warmth.
  final double chirpsPerSecond;

  /// Pulse length in seconds, after [ForestRecipe.fitChirp].
  final double pulseSeconds;

  /// Distance gain, [ForestRecipe.spotGain] of [metres] and [hz].
  final double gain;

  /// Pulses per chirp, after [ForestRecipe.fitChirp].
  final int pulses;

  const CricketTraits({
    required this.pan,
    required this.metres,
    required this.hz,
    required this.chirpsPerSecond,
    required this.pulseSeconds,
    required this.gain,
    required this.pulses,
  });
}

/// The fixed traits of one katydid.
final class KatydidTraits {
  /// Pan in −[ForestRecipe.panWidth]..[ForestRecipe.panWidth].
  final double pan;

  /// Distance in metres.
  final double metres;

  /// Band centre in Hz.
  final double hz;

  /// Band Q.
  final double q;

  /// Pulse rate in Hz.
  final double pulseHz;

  /// Distance gain, [ForestRecipe.spotGain] of [metres] and [hz].
  final double gain;

  const KatydidTraits({
    required this.pan,
    required this.metres,
    required this.hz,
    required this.q,
    required this.pulseHz,
    required this.gain,
  });
}

/// The 12 crickets and 4 katydids of a seed. Every trait comes from its own
/// stratum of the trait's range, so the individuals spread evenly; pan and
/// cricket pitch strata rotate with the seed, the strata that set loudness
/// (distance, tempo, pulses, pulse length) stay with the slot.
final class ForestIndividuals {
  /// Crickets in slot order.
  final List<CricketTraits> crickets;

  /// Katydids in slot order.
  final List<KatydidTraits> katydids;

  /// For each cricket, its two nearest other crickets by pan, nearest first.
  final List<int> _neighbours;

  ForestIndividuals(int seed)
    : crickets = _crickets(seed),
      katydids = _katydids(seed),
      _neighbours = List<int>.filled(2 * ForestRecipe.cricketSlots, 0) {
    _findNeighbours();
  }

  /// One of the two other crickets nearest to [cricket] by pan: [which] 0 is
  /// the nearer, 1 the farther.
  int neighbour(int cricket, int which) => _neighbours[2 * cricket + which];

  static List<CricketTraits> _crickets(int seed) {
    const n = ForestRecipe.cricketSlots;
    const w = ForestRecipe.panWidth;
    final rng = Rng(Rng.mix(seed, 1));
    final panShift = rng.nextU32() % n;
    final pitchShift = rng.nextU32() % n;
    return List<CricketTraits>.generate(n, (k) {
      final pan = _linear(
        -w,
        w,
        (ForestRecipe.cricketPanOrder[k] + panShift) % n,
        rng.range(0.25, 0.75),
        n,
      );
      final metres = _log(
        ForestRecipe.nearMetres,
        ForestRecipe.farMetres,
        ForestRecipe.cricketMetresOrder[k],
        rng.range(0.25, 0.75),
        n,
      );
      final hz = _log(
        ForestRecipe.cricketLowHz,
        ForestRecipe.cricketHighHz,
        (ForestRecipe.cricketPitchOrder[k] + pitchShift) % n,
        rng.range(0.25, 0.75),
        n,
      );
      final tempo = _log(
        ForestRecipe.cricketMinRate,
        ForestRecipe.cricketMaxRate,
        ForestRecipe.cricketTempoOrder[k],
        rng.range(0.25, 0.75),
        n,
      );
      final length = _log(
        ForestRecipe.cricketMinPulseSeconds,
        ForestRecipe.cricketMaxPulseSeconds,
        ForestRecipe.cricketLengthOrder[k],
        rng.range(0.25, 0.75),
        n,
      );
      final (pulses, pulseSeconds) = ForestRecipe.fitChirp(
        ForestRecipe.cricketPulses[k],
        length,
        tempo,
      );
      return CricketTraits(
        pan: pan,
        metres: metres,
        hz: hz,
        chirpsPerSecond: tempo,
        pulseSeconds: pulseSeconds,
        gain: ForestRecipe.spotGain(metres, hz),
        pulses: pulses,
      );
    }, growable: false);
  }

  static List<KatydidTraits> _katydids(int seed) {
    const n = ForestRecipe.katydidSlots;
    const w = ForestRecipe.panWidth;
    final rng = Rng(Rng.mix(seed, 2));
    final panShift = rng.nextU32() % n;
    return List<KatydidTraits>.generate(n, (j) {
      final pan = _linear(
        -w,
        w,
        (ForestRecipe.katydidPanOrder[j] + panShift) % n,
        rng.range(0.25, 0.75),
        n,
      );
      final metres = _log(
        ForestRecipe.nearMetres,
        ForestRecipe.farMetres,
        ForestRecipe.katydidMetresOrder[j],
        rng.range(0.25, 0.75),
        n,
      );
      final hz = _log(
        ForestRecipe.katydidLowHz,
        ForestRecipe.katydidHighHz,
        ForestRecipe.katydidPitchOrder[j],
        rng.range(0.25, 0.75),
        n,
      );
      final q = _linear(
        ForestRecipe.katydidMinQ,
        ForestRecipe.katydidMaxQ,
        ForestRecipe.katydidQOrder[j],
        rng.range(0.25, 0.75),
        n,
      );
      final pulseHz = _log(
        ForestRecipe.katydidMinPulseHz,
        ForestRecipe.katydidMaxPulseHz,
        ForestRecipe.katydidPulseOrder[j],
        rng.range(0.25, 0.75),
        n,
      );
      return KatydidTraits(
        pan: pan,
        metres: metres,
        hz: hz,
        q: q,
        pulseHz: pulseHz,
        gain: ForestRecipe.spotGain(metres, hz),
      );
    }, growable: false);
  }

  /// Stratum [s] of [n] of `lo..hi`, at position [u] inside it, linearly.
  static double _linear(double lo, double hi, int s, double u, int n) =>
      lo + (hi - lo) * (s + u) / n;

  /// Stratum [s] of [n] of `lo..hi`, at position [u] inside it, on a log
  /// scale.
  static double _log(double lo, double hi, int s, double u, int n) =>
      lo * powD(hi / lo, (s + u) / n);

  void _findNeighbours() {
    const n = ForestRecipe.cricketSlots;
    for (var k = 0; k < n; k++) {
      var first = -1, second = -1;
      var d1 = double.infinity, d2 = double.infinity;
      for (var i = 0; i < n; i++) {
        if (i == k) continue;
        final d = (crickets[i].pan - crickets[k].pan).abs();
        if (d < d1) {
          second = first;
          d2 = d1;
          first = i;
          d1 = d;
        } else if (d < d2) {
          second = i;
          d2 = d;
        }
      }
      _neighbours[2 * k] = first;
      _neighbours[2 * k + 1] = second;
    }
  }
}
