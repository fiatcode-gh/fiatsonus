import '../../primitives/rng.dart';
import 'ocean_recipe.dart';

/// The kind of one wave in the set cycle.
enum WaveKind { normal, set, calm }

/// The set cycle: a run of normal waves, a run of set waves, a run of calm
/// waves, repeated. Each run's length is drawn when it begins; run lengths
/// live in [OceanRecipe].
final class WaveSets {
  final Rng _rng;
  WaveKind _kind = WaveKind.calm;
  int _left = 0;

  WaveSets(Rng rng) : _rng = rng;

  /// Restarts the cycle so the next wave begins a normal run.
  void prepare() {
    _kind = WaveKind.calm;
    _left = 0;
  }

  /// Kind of the next wave.
  WaveKind next() {
    if (_left == 0) {
      _kind = switch (_kind) {
        WaveKind.normal => WaveKind.set,
        WaveKind.set => WaveKind.calm,
        WaveKind.calm => WaveKind.normal,
      };
      final lo = OceanRecipe.runMin(_kind);
      final hi = OceanRecipe.runMax(_kind);
      _left = lo + _rng.nextU32() % (hi - lo + 1);
    }
    _left--;
    return _kind;
  }
}
