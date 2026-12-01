import 'dsp_math.dart';
import 'rng.dart';

/// Event timer with uniform gaps. It only decides when events start; the
/// owner draws each event's values from its own generator.
///
/// The wait for the next event is kept as unscaled seconds and converted to
/// frames with the current rate and [scale] when consumed, so event times in
/// seconds do not depend on the sample rate and a [scale] change rescales
/// the pending wait at once.
///
/// Each gap is drawn lazily on the first [nextStart] call after an event
/// (or after [prepare]), so [setGap] between events shapes only the next
/// gap and leaves a wait already drawn alone.
final class EventScheduler {
  static const double _minGap = 0.05;
  static const double _maxGap = 600.0;

  final Rng _rng;
  int _sampleRate = 48000;
  double _min = _minGap;
  double _max = _minGap;
  double _scale = 1.0;

  /// Unscaled seconds still to elapse before the next event; -1 = not drawn.
  double _pending = -1.0;

  /// Frames reached in the current block.
  double _cursor = 0.0;

  EventScheduler(
    Rng rng, {
    required double minSeconds,
    required double maxSeconds,
  }) : _rng = rng {
    setGap(minSeconds, maxSeconds);
  }

  /// Stores the sample rate and forgets the drawn gap and the cursor.
  void prepare(int sampleRate) {
    _sampleRate = sampleRate;
    _pending = -1.0;
    _cursor = 0.0;
  }

  /// Bounds of later gap draws in seconds. Each is clamped to 0.05..600 s,
  /// a NaN bound keeps its previous value, and reversed bounds swap.
  void setGap(double minSeconds, double maxSeconds) {
    final lo = minSeconds.isNaN ? _min : clampD(minSeconds, _minGap, _maxGap);
    final hi = maxSeconds.isNaN ? _max : clampD(maxSeconds, _minGap, _maxGap);
    if (lo <= hi) {
      _min = lo;
      _max = hi;
    } else {
      _min = hi;
      _max = lo;
    }
  }

  /// Multiplies every gap, the pending one included. Default 1.0.
  double get scale => _scale;

  /// Clamped to 0.1..10, NaN ignored. Rescales the pending wait at once.
  set scale(double factor) {
    if (factor.isNaN) return;
    _scale = clampD(factor, 0.1, 10.0);
  }

  /// The next event offset in `[0, frames)`, or -1 when none is left in this
  /// block. Call it until it returns -1, once per block.
  int nextStart(int frames) {
    if (_pending < 0.0) _pending = _rng.range(_min, _max);
    final framesPerSecond = _sampleRate * _scale;
    final at = _cursor + _pending * framesPerSecond;
    if (!(at < frames)) {
      final left = _pending - (frames - _cursor) / framesPerSecond;
      _pending = left > 0.0 ? left : 0.0;
      _cursor = 0.0;
      return -1;
    }
    _cursor = at;
    _pending = -1.0;
    return at.toInt();
  }
}
