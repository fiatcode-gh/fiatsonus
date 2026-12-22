import 'dart:math' as math;
import 'dart:typed_data';

/// Level windows per second: a window is `sampleRate ~/ kLevelWindowsPerSecond`
/// frames or more, in whole written chunks.
const int kLevelWindowsPerSecond = 4;

/// The level of digital silence, and the floor of every level, in dBFS.
const double kLevelFloorDbfs = -100.0;

/// Measures the RMS level of the 16-bit stereo chunks the engine writes,
/// while [on] (contract amendment 2). Off it costs one branch per chunk.
final class LevelMeter {
  LevelMeter({required int sampleRate, required this._onLevel})
    : _windowSamples = 2 * (sampleRate ~/ kLevelWindowsPerSecond);

  /// Samples (both channels) in a window.
  final int _windowSamples;
  final void Function(double dbfs) _onLevel;
  bool _on = false;
  int _sumSquares = 0;
  int _samples = 0;

  bool get on => _on;

  /// Switching on or off drops the partial window.
  set on(bool value) {
    _on = value;
    _sumSquares = 0;
    _samples = 0;
  }

  /// While on, adds [interleaved] to the window and calls `onLevel` with the
  /// window's level once it holds `sampleRate ~/ kLevelWindowsPerSecond`
  /// frames or more; then starts the next window.
  void add(Int16List interleaved) {
    if (!_on) return;
    var sum = _sumSquares;
    for (var i = 0; i < interleaved.length; i++) {
      final s = interleaved[i];
      sum += s * s;
    }
    _sumSquares = sum;
    _samples += interleaved.length;
    if (_samples < _windowSamples) return;
    final dbfs = math.max(
      kLevelFloorDbfs,
      10 * math.log(_sumSquares / _samples / (32768.0 * 32768.0)) / math.ln10,
    );
    _sumSquares = 0;
    _samples = 0;
    _onLevel(dbfs);
  }
}
