import 'dart:typed_data';

import '../../core/engine_constants.dart';
import '../../primitives/biquad.dart';
import '../../primitives/noise_table.dart';
import '../../primitives/panner.dart';
import 'city_recipe.dart';

/// One pass-by slot: mono pink tires through a band-pass and an engine
/// (naive saws or brown noise) through a low-pass, under one raised-cosine
/// envelope, panned along the road and falling in pitch. Envelope, pan and
/// pitch are evaluated at block ends; the gains ramp per sample in between
/// and the pass-by's last frame takes the end value, exactly 0.
final class CityVehicle {
  final Biquad _tireBand = Biquad();
  final Biquad _engineLowPass = Biquad();
  final Float32List _source = Float32List(kBlockFrames);
  final Float32List _engine = Float32List(kBlockFrames);

  // Per-oscillator saw phases and detunes.
  final Float64List _phase = Float64List(3);
  final Float64List _detune = Float64List(3);

  int _rate = 48000;
  bool _active = false;

  // Per-pass values fixed at begin.
  int _offset = 0;
  int _length = 2;
  double _tireLevel = 0.0;
  double _engineLevel = 0.0;
  double _metres = 20.0;
  double _angle = 0.0;
  int _direction = 1;
  double _drop = 0.0;
  double _tireHz = 0.0;
  double _tireQ = 0.0;
  double _engineHz = 0.0;
  double _engineLowPassHz = 0.0;
  int _oscillators = 2;
  int _pinkPos = 0;
  int _brownPos = 0;
  bool _toneEngine = true;
  bool _audible = true;

  // Frames rendered so far, and the gains reached at the last one.
  int _age = 0;
  double _gainL = 0.0;
  double _gainR = 0.0;

  void prepare(int sampleRate) {
    _rate = sampleRate;
    _tireBand.prepare(sampleRate);
    _engineLowPass.prepare(sampleRate);
    reset();
  }

  /// Starts a pass-by [offset] frames into the next [render] block
  /// (`0 <= offset < frames`), restarting an active one. [direction] is +1
  /// or −1; table positions must lie inside their tables.
  void begin({
    required int offset,
    required double seconds,
    required double tireLevel,
    required double engineLevel,
    required double metres,
    required double angle,
    required int direction,
    required double drop,
    required double tireHz,
    required double tireQ,
    required double engineHz,
    required double engineLowPassHz,
    required int oscillators,
    required double detune0,
    required double detune1,
    required double detune2,
    required int pinkPos,
    required int brownPos,
    required bool toneEngine,
    required bool audible,
  }) {
    _offset = offset;
    final n = (seconds * _rate).round();
    _length = n > 2 ? n : 2;
    _tireLevel = tireLevel;
    _engineLevel = engineLevel;
    _metres = metres;
    _angle = angle;
    _direction = direction;
    _drop = drop;
    _tireHz = tireHz;
    _tireQ = tireQ;
    _engineHz = engineHz;
    _engineLowPassHz = engineLowPassHz;
    _oscillators = oscillators;
    _detune[0] = detune0;
    _detune[1] = detune1;
    _detune[2] = detune2;
    _phase[0] = 0.5;
    _phase[1] = 0.5;
    _phase[2] = 0.5;
    _pinkPos = pinkPos;
    _brownPos = brownPos;
    _toneEngine = toneEngine;
    _audible = audible;
    _tireBand.reset();
    _engineLowPass.reset();
    _age = 0;
    _gainL = 0.0;
    _gainR = 0.0;
    _active = true;
  }

  /// Whether the pass-by has frames left to render.
  bool get isActive => _active;

  /// Whether both filter states are exactly 0.0.
  bool get isQuiet => _tireBand.isQuiet && _engineLowPass.isQuiet;

  /// Adds this block of the pass-by into [busL]/[busR]. [tires] and
  /// [engines] select the parts; [wobble0]..[wobble2] (−1..1) move each
  /// oscillator's pitch by up to `engineWobbleDepth`.
  void render(
    NoiseBank noise,
    Float32List busL,
    Float32List busR,
    int frames, {
    required bool tires,
    required bool engines,
    required double wobble0,
    required double wobble1,
    required double wobble2,
  }) {
    if (!_active) return;
    final start = _offset;
    _offset = 0;
    final rest = _length - _age;
    final avail = frames - start;
    final n = avail < rest ? avail : rest;
    final end = _age + n;
    // Position of the block's last frame, −1 at the first, +1 at the last.
    final u = -1.0 + 2.0 * (end - 1) / (_length - 1);
    final bell = CityRecipe.bell(u);
    final pan = CityRecipe.panAt(u, _metres, _angle, _direction);
    final gainL = Panner.left(pan) * bell;
    final gainR = Panner.right(pan) * bell;

    if (_audible && (tires || engines)) {
      final f = CityRecipe.pitchFactor(u, _metres, _drop);
      final s = _source;
      if (tires) {
        _pinkPos = noise.pink.readMono(s, 0, _pinkPos, 0, n);
        _tireBand.set(BiquadType.bandPass, _tireHz * f, _tireQ);
        _tireBand.processMono(s, 0, n);
        final level = _tireLevel;
        for (var i = 0; i < n; i++) {
          s[i] *= level;
        }
      } else {
        s.fillRange(0, n, 0.0);
      }
      if (engines) {
        final e = _engine;
        if (_toneEngine) {
          _saws(e, n, f, wobble0, wobble1, wobble2);
          _engineLowPass.set(
            BiquadType.lowPass,
            _engineLowPassHz * f,
            CityRecipe.engineQ,
          );
        } else {
          _brownPos = noise.brown.readMono(e, 0, _brownPos, 0, n);
          _engineLowPass.set(
            BiquadType.lowPass,
            CityRecipe.engineNoiseRatio * _engineHz * f,
            CityRecipe.engineNoiseQ,
          );
        }
        _engineLowPass.processMono(e, 0, n);
        final level = _engineLevel;
        for (var i = 0; i < n; i++) {
          s[i] += e[i] * level;
        }
      }

      // The first frame of the pass-by sits at the bell's zero; every later
      // frame ramps from the previous frame's gains, and the block's last
      // frame takes the end value exactly.
      final first = _age == 0 ? 1 : 0;
      final steps = n - first;
      if (steps > 0) {
        final dL = (gainL - _gainL) / steps;
        final dR = (gainR - _gainR) / steps;
        var gL = _gainL;
        var gR = _gainR;
        final last = n - 1;
        for (var i = first; i < last; i++) {
          gL += dL;
          gR += dR;
          final x = s[i];
          busL[start + i] += x * gL;
          busR[start + i] += x * gR;
        }
        final x = s[last];
        busL[start + last] += x * gainL;
        busR[start + last] += x * gainR;
      }
    }

    _age = end;
    _gainL = gainL;
    _gainR = gainR;
    if (end >= _length) reset();
  }

  /// Writes the summed saws into `out[0..n)` at pitch factor [f].
  void _saws(
    Float32List out,
    int n,
    double f,
    double wobble0,
    double wobble1,
    double wobble2,
  ) {
    out.fillRange(0, n, 0.0);
    final count = _oscillators;
    final scale = 2.0 / count;
    final base = _engineHz * f / _rate;
    const depth = CityRecipe.engineWobbleDepth;
    for (var k = 0; k < count; k++) {
      final wobble = k == 0 ? wobble0 : (k == 1 ? wobble1 : wobble2);
      final inc = base * (1.0 + _detune[k]) * (1.0 + depth * wobble);
      var phase = _phase[k];
      for (var i = 0; i < n; i++) {
        // `(2·phase − 1) / count`, summed over the oscillators.
        out[i] += phase * scale - 1.0 / count;
        phase += inc;
        if (phase >= 1.0) phase -= 1.0;
      }
      _phase[k] = phase;
    }
  }

  /// Deactivates the pass-by and zeroes both filter states.
  void reset() {
    _active = false;
    _offset = 0;
    _tireBand.reset();
    _engineLowPass.reset();
    _gainL = 0.0;
    _gainR = 0.0;
  }
}
