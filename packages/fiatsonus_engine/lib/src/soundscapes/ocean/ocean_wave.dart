import 'dart:math' as math;
import 'dart:typed_data';

import '../../core/engine_constants.dart';
import '../../primitives/biquad.dart';
import '../../primitives/block_ops.dart';
import '../../primitives/dsp_math.dart';
import '../../primitives/envelope.dart';
import '../../primitives/noise_table.dart';
import '../../primitives/panner.dart';
import 'ocean_recipe.dart';

// Scratch shared by every wave: a wave fills and spends them inside one
// [OceanWave.render] call.
final Float32List _sourceL = Float32List(kBlockFrames);
final Float32List _sourceR = Float32List(kBlockFrames);
final Float32List _pinkL = Float32List(kBlockFrames);
final Float32List _pinkR = Float32List(kBlockFrames);
final Float32List _whiteL = Float32List(kBlockFrames);
final Float32List _whiteR = Float32List(kBlockFrames);
final Float32List _thump = Float32List(kBlockFrames);

/// One wave event: build, break and wash of pink and white noise through one
/// moving stereo low-pass, with an optional brown-noise thump at the break
/// start through a second, fixed low-pass. The break trades pink for white
/// (`surfPink`, `whiteMix`) and the wash keeps a bright white share
/// (`washWhiteEnd`) under a low-pass that never rises, while its pink thins
/// towards `washPinkEnd` and a late backwash bump lifts its level. Foam is
/// driven from the break rise on (`foamBreak`), pebbles by the uprush and
/// the backwash. Two caller-supplied roughness walks move the pink and white
/// amounts from the break on (`roughDepth`). A spilling wave rises slower,
/// breaks duller and never thumps. Every shape value is evaluated at block
/// ends and ramped per sample in between; the wave ends on exactly 0.
final class OceanWave {
  final Biquad _lowPass = Biquad();
  final Biquad _thumpLowPass = Biquad();
  final Envelope _envelope = Envelope();

  int _rate = 48000;
  bool _active = false;

  // Per-wave values fixed at begin.
  int _offset = 0;
  int _build = 1;
  int _break = 1;
  int _wash = 1;
  int _rise = 1;
  int _length = 3;
  double _size = 0.0;
  double _breakHz = 0.0;
  double _washEndHz = 0.0;
  double _gainL = 0.0;
  double _gainR = 0.0;
  int _pinkPos = 0;
  int _whitePos = 0;
  bool _thumpOn = false;
  double _thumpL = 0.0;
  double _thumpR = 0.0;
  int _brownChannel = 0;
  int _brownPos = 0;

  // Frames rendered so far, and the values reached at the last block end.
  int _age = 0;
  double _level = 0.0;
  double _pink = 1.0;
  double _white = 0.0;
  double _foamDrive = 0.0;
  double _pebbleDrive = 0.0;

  void prepare(int sampleRate) {
    _rate = sampleRate;
    _lowPass.prepare(sampleRate);
    _thumpLowPass.prepare(sampleRate);
    _thumpLowPass.set(
      BiquadType.lowPass,
      OceanRecipe.thumpLowPassHz,
      OceanRecipe.lowPassQ,
    );
    _envelope.prepare(sampleRate);
    reset();
  }

  /// Starts a wave [offset] frames into the next [render] block
  /// (`0 <= offset < frames`). Phase lengths are converted to frames here;
  /// table positions must lie inside their tables. A [spilling] wave rises
  /// over `spillRiseFactor × breakRiseSeconds`, breaks at
  /// `breakHz × spillBreakHzFactor` and ignores [thump].
  void begin({
    required int offset,
    required double size,
    required double buildSeconds,
    required double breakSeconds,
    required double washSeconds,
    required double pan,
    required double breakHz,
    required double washEndHz,
    required int pinkPos,
    required int whitePos,
    required bool thump,
    required double thumpDecaySeconds,
    required int brownChannel,
    required int brownPos,
    required bool spilling,
  }) {
    _offset = offset;
    _build = _frames(buildSeconds);
    _break = _frames(breakSeconds);
    _wash = _frames(washSeconds);
    final riseSeconds = spilling
        ? OceanRecipe.spillRiseFactor * OceanRecipe.breakRiseSeconds
        : OceanRecipe.breakRiseSeconds;
    final rise = _frames(riseSeconds);
    final half = _break ~/ 2;
    _rise = rise < half ? rise : (half > 1 ? half : 1);
    _length = _build + _break + _wash;
    _size = size;
    final hz = spilling ? breakHz * OceanRecipe.spillBreakHzFactor : breakHz;
    _breakHz = hz;
    // The wash low-pass never rises.
    _washEndHz = washEndHz < hz ? washEndHz : hz;
    final amplitude = OceanRecipe.waveGain * size * math.sqrt2;
    _gainL = amplitude * Panner.left(pan);
    _gainR = amplitude * Panner.right(pan);
    _pinkPos = pinkPos;
    _whitePos = whitePos;
    _thumpOn = thump && !spilling;
    final thumpAmplitude = OceanRecipe.thumpGain * size;
    _thumpL = thumpAmplitude * Panner.left(pan);
    _thumpR = thumpAmplitude * Panner.right(pan);
    _brownChannel = brownChannel;
    _brownPos = brownPos;
    _envelope.begin(0);
    if (_thumpOn) {
      _envelope
        ..lineTo(1, OceanRecipe.thumpAttackSeconds)
        ..expTo(Envelope.floor, thumpDecaySeconds);
    }
    _lowPass.reset();
    _thumpLowPass.reset();
    _age = 0;
    _level = 0.0;
    _pink = 1.0;
    _white = 0.0;
    _foamDrive = 0.0;
    _pebbleDrive = 0.0;
    _active = true;
  }

  int _frames(double seconds) {
    final n = (seconds * _rate).round();
    return n > 1 ? n : 1;
  }

  int get buildFrames => _build;
  int get breakFrames => _break;
  int get washFrames => _wash;
  int get riseFrames => _rise;
  int get lengthFrames => _length;

  /// Whether the wave has frames left to render.
  bool get isActive => _active;

  /// Whether both filter states are exactly 0.0.
  bool get isQuiet => _lowPass.isQuiet && _thumpLowPass.isQuiet;

  /// The foam drive at the end of the last rendered block.
  double get foamDrive => _foamDrive;

  /// The pebble drive at the end of the last rendered block.
  double get pebbleDrive => _pebbleDrive;

  /// Break-rise curve `s` at [age] inside the break.
  double _rise01(int age) {
    final u = (age - _build) / _rise;
    final c = u < 1.0 ? u : 1.0;
    return c * c * (3.0 - 2.0 * c);
  }

  /// Wash progress `x` at [age] inside the wash.
  double _wash01(int age) => (age - _build - _break) / _wash;

  /// Roughness weight at [age]: 0 in the build, the rise curve in the
  /// break, `1 − x` in the wash, 0 from the wave end on.
  double _roughAt(int age) {
    if (age < _build) return 0.0;
    if (age < _build + _break) return _rise01(age);
    if (age < _length) return 1.0 - _wash01(age);
    return 0.0;
  }

  /// Amplitude shape at [age] frames from the wave start.
  double levelAt(int age) {
    if (age < _build) {
      final t = age / _build;
      return OceanRecipe.buildLevel * t * t;
    }
    if (age < _build + _break) {
      return OceanRecipe.buildLevel +
          (1.0 - OceanRecipe.buildLevel) * _rise01(age);
    }
    if (age < _length) {
      final x = _wash01(age);
      return powD(1.0 - x, OceanRecipe.washCurve) +
          OceanRecipe.backwashLevel * OceanRecipe.backwashBump(x);
    }
    return 0.0;
  }

  /// Low-pass frequency at [age] frames from the wave start.
  double lowPassHzAt(int age) {
    if (age < _build) {
      return OceanRecipe.buildStartHz *
          powD(OceanRecipe.buildSweepRatio, age / _build);
    }
    if (age < _build + _break) {
      return OceanRecipe.breakStartHz *
          powD(_breakHz / OceanRecipe.breakStartHz, _rise01(age));
    }
    if (age < _length) {
      return _breakHz * powD(_washEndHz / _breakHz, _wash01(age));
    }
    return _washEndHz;
  }

  /// Pink-noise amount at [age] frames from the wave start.
  double pinkAt(int age) {
    if (age < _build) return 1.0;
    if (age < _build + _break) {
      return 1.0 + (OceanRecipe.surfPink - 1.0) * _rise01(age);
    }
    if (age < _length) {
      return OceanRecipe.surfPink +
          (OceanRecipe.washPinkEnd - OceanRecipe.surfPink) * _wash01(age);
    }
    return OceanRecipe.washPinkEnd;
  }

  /// White-noise amount at [age] frames from the wave start.
  double whiteAt(int age) {
    if (age < _build) return 0.0;
    if (age < _build + _break) return OceanRecipe.whiteMix * _rise01(age);
    if (age < _length) {
      return OceanRecipe.whiteMix +
          (OceanRecipe.washWhiteEnd - OceanRecipe.whiteMix) * _wash01(age);
    }
    return 0.0;
  }

  /// Foam drive at [age] frames from the wave start.
  double foamDriveAt(int age) {
    if (age < _build || age >= _length) return 0.0;
    if (age < _build + _break) {
      return _size * OceanRecipe.foamBreak * _rise01(age);
    }
    final y = 1.0 - _wash01(age);
    return _size * y * y;
  }

  /// Pebble drive at [age] frames from the wave start: the uprush and the
  /// backwash, weighted, over the wash; 0 elsewhere.
  double pebbleDriveAt(int age) {
    if (age < _build + _break || age >= _length) return 0.0;
    final x = _wash01(age);
    final y = 1.0 - x;
    final washDrive = _size * y * y;
    return OceanRecipe.pebbleUprushWeight * washDrive +
        OceanRecipe.pebbleBackwashWeight * _size * OceanRecipe.backwashBump(x);
  }

  /// Adds this block of the wave into [busL]/[busR]. A wave that is not
  /// [audible] still advances its age and drives. [pinkWalk] and
  /// [whiteWalk] (-1..1) move the pink and white amounts by up to
  /// `roughDepth` of themselves from the break on.
  void render(
    NoiseBank noise,
    Float32List busL,
    Float32List busR,
    int frames, {
    required bool audible,
    required double pinkWalk,
    required double whiteWalk,
  }) {
    if (!_active) return;
    final start = _offset;
    _offset = 0;
    final rest = _length - _age;
    final avail = frames - start;
    final n = avail < rest ? avail : rest;
    final end = _age + n;
    final level = levelAt(end);
    final rough = OceanRecipe.roughDepth * _roughAt(end);
    final pink = pinkAt(end) * (1.0 + rough * pinkWalk);
    final white = whiteAt(end) * (1.0 + rough * whiteWalk);

    if (audible) {
      final sL = _sourceL;
      final sR = _sourceR;
      clearBlock(sL, n);
      clearBlock(sR, n);
      _pinkPos = noise.pink.read(_pinkL, _pinkR, _pinkPos, n, 1.0);
      _whitePos = noise.white.read(_whiteL, _whiteR, _whitePos, n, 1.0);
      addRamp(_pinkL, sL, n, _pink, pink);
      addRamp(_pinkR, sR, n, _pink, pink);
      addRamp(_whiteL, sL, n, _white, white);
      addRamp(_whiteR, sR, n, _white, white);
      _lowPass.set(BiquadType.lowPass, lowPassHzAt(end), OceanRecipe.lowPassQ);
      _lowPass.processStereo(sL, sR, n);

      final gL = _gainL;
      final gR = _gainR;
      final last = n - 1;
      final dg = (level - _level) / n;
      var g = _level;
      for (var i = 0; i < last; i++) {
        g += dg;
        busL[start + i] += sL[i] * g * gL;
        busR[start + i] += sR[i] * g * gR;
      }
      // The block's last frame takes the end value exactly, so a wave ends
      // on exactly 0.
      busL[start + last] += sL[last] * level * gL;
      busR[start + last] += sR[last] * level * gR;

      if (_thumpOn && !_envelope.isDone) {
        final at = _build - _age;
        final from = at > 0 ? at : 0;
        if (from < n) {
          final m = _thump;
          _brownPos = noise.brown.readMono(
            m,
            _brownChannel,
            _brownPos,
            from,
            n,
          );
          _thumpLowPass.processMono(m, from, n);
          _envelope.process(m, from, n);
          final tL = _thumpL;
          final tR = _thumpR;
          for (var i = from; i < n; i++) {
            final x = m[i];
            busL[start + i] += x * tL;
            busR[start + i] += x * tR;
          }
        }
      }
    }

    _age = end;
    _level = level;
    _pink = pink;
    _white = white;
    _foamDrive = foamDriveAt(end);
    _pebbleDrive = pebbleDriveAt(end);
    if (end >= _length) reset();
  }

  /// Deactivates the wave and its thump and zeroes both filter states.
  void reset() {
    _active = false;
    _offset = 0;
    _lowPass.reset();
    _thumpLowPass.reset();
    _envelope.reset();
    _foamDrive = 0.0;
    _pebbleDrive = 0.0;
  }
}
