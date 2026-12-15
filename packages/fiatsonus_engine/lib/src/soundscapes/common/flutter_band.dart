import 'dart:typed_data';

import '../../primitives/biquad.dart';
import '../../primitives/block_ops.dart';
import '../../primitives/dsp_math.dart';
import '../../primitives/modulator.dart';
import '../../primitives/noise_table.dart';
import '../../primitives/rng.dart';

/// One additive stereo noise band (noise table → band-pass → gain) whose gain
/// rides a slow and a fast random walk, each with a depth relative to the
/// base level (S3). Render it exactly once per engine block: each call
/// advances both walks one block (the master always renders whole
/// kBlockFrames blocks). Owns no audio buffers; allocates only in prepare.
final class FlutterBand {
  final double _slowMinHz;
  final double _slowMaxHz;
  final double _fastMinHz;
  final double _fastMaxHz;

  final Biquad _bp = Biquad();
  late NoiseTable _table;
  late Modulator _slow;
  late Modulator _fast;
  int _pos = 0;
  double _gain = 0.0;
  bool _first = true;

  FlutterBand({
    required this._slowMinHz,
    required this._slowMaxHz,
    required this._fastMinHz,
    required this._fastMaxHz,
  });

  /// Draws the table position, then the slow walk, then the fast walk from
  /// [rng], which must be the band's own generator (P5); the walks keep it.
  /// The filter is a passthrough until [setBand], so call [setBand] after
  /// this and before the first [render].
  void prepare(int sampleRate, Rng rng, NoiseTable table) {
    _table = table;
    _pos = rng.nextU32() % table.length;
    _slow = Modulator(rng, minHz: _slowMinHz, maxHz: _slowMaxHz)
      ..prepare(sampleRate);
    _fast = Modulator(rng, minHz: _fastMinHz, maxHz: _fastMaxHz)
      ..prepare(sampleRate);
    _bp.prepare(sampleRate);
    _gain = 0.0;
    _first = true;
  }

  /// Band-pass at [centreHz] with [q]; cheap to call every block.
  void setBand(double centreHz, double q) =>
      _bp.set(BiquadType.bandPass, centreHz, q);

  /// Adds one block of the band into [busL]/[busR]. [tempL]/[tempR] are
  /// caller scratch of at least [frames] samples and are overwritten;
  /// `1 <= frames <= kBlockFrames`. [level] is clamped to 0..4 (S1), NaN to
  /// 0; the depths are clamped to 0..1 by the walks. The gain ramps from the
  /// previous block's gain (the first block starts at its own gain). While
  /// the gain is 0 at both ends of a block the table is not read, its
  /// position does not move and the filter does not run, but the walks
  /// still advance.
  void render(
    Float32List tempL,
    Float32List tempR,
    Float32List busL,
    Float32List busR,
    int frames,
    double level,
    double slowDepth,
    double fastDepth,
  ) {
    _slow.next();
    _fast.next();
    final g = _fast.modulate(
      _slow.modulate(clampD(level, 0.0, 4.0), slowDepth),
      fastDepth,
    );
    if (_first) {
      _gain = g;
      _first = false;
    }
    final g0 = _gain;
    _gain = g;
    if (g0 == 0.0 && g == 0.0) return;
    _pos = _table.read(tempL, tempR, _pos, frames, 1.0);
    _bp.processStereo(tempL, tempR, frames);
    addRamp(tempL, busL, frames, g0, g);
    addRamp(tempR, busR, frames, g0, g);
  }

  /// Gain reached at the end of the last [render] (0 before the first);
  /// for diagnostics.
  double get gain => _gain;

  /// Clears the filter state only (S8); walks, position and gain continue.
  void reset() => _bp.reset();

  bool get isQuiet => _bp.isQuiet;
}
