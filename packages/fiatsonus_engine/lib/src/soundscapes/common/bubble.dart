import 'dart:math' as math;

import '../../primitives/dsp_math.dart';
import '../../primitives/envelope.dart';

/// The ring of an air bubble in water as a function of its pitch (van den
/// Doel 2005, for a bubble of radius 3/hz m), shared by every soundscape
/// that plays sine bubbles.
abstract final class Bubble {
  /// Damping per second of a bubble at [hz], clamped to 20..20000 Hz.
  static double damping(double hz) {
    final h = clampD(hz, 20, 20000);
    return 0.0433 * h + 0.001386 * h * math.sqrt(h);
  }

  /// Seconds for a decay at `scale × damping(hz)` to reach the envelope
  /// floor (−80 dB), capped at [maxSeconds]. [scale] must be positive.
  static double seconds(double hz, double scale, double maxSeconds) => math.min(
    math.log(1 / Envelope.floor) / (scale * damping(hz)),
    maxSeconds,
  );
}
