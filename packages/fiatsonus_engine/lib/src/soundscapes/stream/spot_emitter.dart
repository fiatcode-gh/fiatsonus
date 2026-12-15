import 'dart:math' as math;

import '../../primitives/dsp_math.dart';
import '../../primitives/rng.dart';

/// Grain timer like `GrainCloud` whose gaps are
/// `(1 − regularity) × Exp(1) + regularity` mean gaps: every gap keeps at
/// least `regularity` of a mean gap, so a spot's bubbles never bunch the way
/// a pure Poisson stream does. Regularity 0 gives `GrainCloud`'s offsets for
/// an equal generator.
///
/// The wait for the next start is kept in mean gaps and converted to frames
/// with the current rate when consumed, so a rate change rescales the
/// pending wait at once.
final class SpotEmitter {
  final Rng _rng;
  final double _regularity;
  int _sampleRate = 48000;
  double _rate = 0.0;

  /// Variate still to elapse before the next start, in mean gaps; -1 = not
  /// drawn.
  double _pending = -1.0;

  /// Frames reached in the current block.
  double _cursor = 0.0;

  /// [regularity] is clamped to 0..0.95; NaN acts as 0.
  SpotEmitter(Rng rng, {required double regularity})
    : _rng = rng,
      _regularity = clampD(regularity, 0.0, 0.95);

  /// Stores the sample rate and forgets any drawn gap.
  void prepare(int sampleRate) {
    _sampleRate = sampleRate;
    _pending = -1.0;
    _cursor = 0.0;
  }

  /// Starts per second.
  double get rate => _rate;

  /// Clamped to 0..4000, NaN acts as 0. Rescales the pending wait at once.
  set rate(double perSecond) {
    _rate = clampD(perSecond, 0.0, 4000.0);
  }

  /// Gap variate with mean 1.
  double _draw() =>
      (1.0 - _regularity) * -math.log(1.0 - _rng.nextDouble()) + _regularity;

  /// The next start offset in `[0, frames)`, or -1 when none is left in
  /// this block. Call it until it returns -1, once per block.
  int nextStart(int frames) {
    if (_rate <= 0.0) {
      _pending = -1.0;
      _cursor = 0.0;
      return -1;
    }
    if (_pending < 0.0) _pending = _draw();
    final framesPerGap = _sampleRate / _rate;
    final at = _cursor + _pending * framesPerGap;
    // Also waits when `at` is not finite (a rate near zero).
    if (!(at < frames)) {
      final left = _pending - (frames - _cursor) / framesPerGap;
      _pending = left > 0.0 ? left : 0.0;
      _cursor = 0.0;
      return -1;
    }
    _cursor = at;
    _pending = _draw();
    return at.toInt();
  }
}
