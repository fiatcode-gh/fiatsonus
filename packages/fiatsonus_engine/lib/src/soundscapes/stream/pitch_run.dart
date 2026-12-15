/// A spot's pitch offset x (natural log of a pitch ratio) in
/// `−limit..limit`: mostly a run that steps up or down by small amounts,
/// sometimes turning, and turning back at the limits; a [freeShare] of the
/// calls instead draws a free offset and leaves the run where it was.
final class PitchRun {
  /// Shortest run step.
  static const double _stepMin = 0.02;

  /// Run step span above [_stepMin].
  static const double _stepSpan = 0.05;

  /// Chance that a run step turns.
  static const double _flipShare = 0.15;

  /// Largest offset either way.
  final double limit;

  /// Share of calls that draw a free offset.
  final double freeShare;

  double _x = 0.0;
  double _dir = 1.0;

  /// Starts at x = 0, running up.
  PitchRun(this.limit, this.freeShare);

  /// The next offset for uniforms [modeR], [pitchR] and [flipR] in 0..1.
  double next(double modeR, double pitchR, double flipR) {
    if (modeR < freeShare) return -limit + 2 * limit * pitchR;
    if (flipR < _flipShare) _dir = -_dir;
    var x = _x + _dir * (_stepMin + _stepSpan * pitchR);
    if (x > limit) {
      x = limit;
      _dir = -_dir;
    } else if (x < -limit) {
      x = -limit;
      _dir = -_dir;
    }
    _x = x;
    return x;
  }
}
