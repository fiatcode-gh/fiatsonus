import 'dart:typed_data';

import '../../primitives/biquad.dart';
import '../../primitives/dsp_math.dart';
import '../../primitives/noise_table.dart';
import '../../primitives/panner.dart';
import 'forest_individuals.dart';
import 'forest_recipe.dart';

/// A train of raised-cosine pulses: the clock, envelope, band-noise source
/// and pan both insect voices share. Counters are whole samples; a train may
/// start anywhere in a block and its pulses cross block edges freely.
abstract base class _PulseTrain {
  final Biquad _band = Biquad();
  late NoiseTable _white;
  int _noisePos = 0;
  double _panL = 0.0;
  double _panR = 0.0;

  int _len = 1;
  double _invLen = 1.0;
  int _period = 1;
  int _pulses = 0;
  int _pulse = 0;
  int _wait = 0;
  int _pos = 0;
  bool _active = false;

  /// Whether a pulse train is pending or sounding.
  bool get isActive => _active;

  void _prepareTrain(
    int sampleRate,
    NoiseTable white,
    int noisePos,
    double pan,
  ) {
    _band.prepare(sampleRate);
    _white = white;
    _noisePos = noisePos;
    _panL = Panner.left(pan);
    _panR = Panner.right(pan);
    reset();
  }

  /// Starts [pulses] pulses of [len] samples, [period] samples apart, [offset]
  /// frames into the next rendered block.
  void _start(int offset, int len, int period, int pulses) {
    _len = len;
    _invLen = 1.0 / len;
    _period = period;
    _pulses = pulses;
    _pulse = 0;
    _pos = 0;
    _wait = offset;
    _active = true;
    _band.reset();
  }

  /// Finishes the pulse in progress and drops the rest of the train. Between
  /// pulses, or before the train starts, the voice stops at once.
  void endAfterPulse() {
    if (!_active) return;
    if (_wait == 0 && _pos > 0 && _pos < _len) {
      _pulses = _pulse + 1;
    } else {
      _active = false;
    }
  }

  /// Silences the voice at once.
  void reset() {
    _active = false;
    _wait = 0;
    _pos = 0;
    _pulse = 0;
    _band.reset();
  }

  /// Adds the train into the first [frames] samples of [left] and [right].
  /// [scratch] is a caller-owned buffer of at least [frames] samples.
  void render(
    Float32List left,
    Float32List right,
    int frames,
    Float32List scratch,
  ) {
    if (!_active) return;
    var i = 0;
    if (_wait > 0) {
      if (_wait >= frames) {
        _wait -= frames;
        return;
      }
      i = _wait;
      _wait = 0;
    }
    while (i < frames) {
      if (_pos < _len) {
        final rest = _len - _pos;
        final end = frames - i < rest ? frames : i + rest;
        _pulseRun(left, right, scratch, i, end, _pos);
        _pos += end - i;
        i = end;
        if (_pos == _len) {
          if (++_pulse == _pulses) {
            _active = false;
            return;
          }
          if (_pos >= _period) _pos = 0;
        }
      } else {
        final rest = _period - _pos;
        final end = frames - i < rest ? frames : i + rest;
        _pos += end - i;
        i = end;
        if (_pos == _period) _pos = 0;
      }
    }
  }

  /// Adds pulse samples `k0 ..` of pulse [_pulse] into `[start, end)`.
  void _pulseRun(
    Float32List left,
    Float32List right,
    Float32List scratch,
    int start,
    int end,
    int k0,
  );

  /// Writes band-passed mono table noise into `scratch[start..end)`.
  void _bandNoise(Float32List scratch, int start, int end) {
    _noisePos = _white.readMono(scratch, 0, _noisePos, start, end);
    _band.processMono(scratch, start, end);
  }

  /// Raised cosine at pulse sample [k]: exactly 0 at `k = 0`, 1 at the
  /// centre.
  @pragma('vm:prefer-inline')
  double _env(int k) {
    final p = 0.75 + k * _invLen;
    return 0.5 + 0.5 * sine01(p < 1.0 ? p : p - 1.0);
  }
}

/// One cricket: chirps of sine pulses with a share of band noise at the
/// carrier, an optional level ramp across the chirp and an optional pitch
/// droop inside each pulse.
final class CricketVoice extends _PulseTrain {
  final double _noiseShare;
  final double _chirpRampDb;
  final double _pulseDroop;

  int _rate = 48000;
  double _hz = 0.0;
  int _pulseLen = 1;
  int _pulsePeriod = 1;
  int _chirpPulses = 0;
  double _noiseGain = 0.0;
  double _level = 0.0;
  double _inc = 0.0;
  double _phase = 0.0;

  /// The levers default to the recipe; only tests and ear rounds pass them.
  CricketVoice({
    this._noiseShare = ForestRecipe.cricketNoiseShare,
    this._chirpRampDb = ForestRecipe.chirpRampDb,
    this._pulseDroop = ForestRecipe.pulseDroop,
  });

  /// Takes the cricket's [traits]; the band noise reads [white] from
  /// [noisePos] on.
  void prepare(
    int sampleRate,
    CricketTraits traits,
    NoiseTable white,
    int noisePos,
  ) {
    _prepareTrain(sampleRate, white, noisePos, traits.pan);
    _rate = sampleRate;
    _hz = traits.hz;
    _chirpPulses = traits.pulses;
    _pulseLen = (traits.pulseSeconds * sampleRate).round();
    _pulsePeriod =
        (traits.pulseSeconds * ForestRecipe.pulsePeriodRatio * sampleRate)
            .round();
    _band.set(BiquadType.bandPass, _hz, ForestRecipe.cricketNoiseQ);
    _noiseGain =
        _noiseShare *
        0.7071 *
        ForestRecipe.bandNoiseNorm(_hz, ForestRecipe.cricketNoiseQ, sampleRate);
  }

  /// Starts a chirp [offset] frames into the next rendered block, its last
  /// pulse at [level], the carrier at `hz × pitchScale`.
  void begin(int offset, double level, double pitchScale) {
    _level = level;
    _inc = _hz * pitchScale / _rate;
    _phase = 0.0;
    _start(offset, _pulseLen, _pulsePeriod, _chirpPulses);
  }

  @override
  void _pulseRun(
    Float32List left,
    Float32List right,
    Float32List scratch,
    int start,
    int end,
    int k0,
  ) {
    final n = _chirpPulses;
    final level = n > 1 && _chirpRampDb != 0.0
        ? _level * dbToGain(-_chirpRampDb * (n - 1 - _pulse) / (n - 1))
        : _level;
    final gl = level * _panL, gr = level * _panR;
    final ng = _noiseGain, inc = _inc, drop = _inc * _pulseDroop * _invLen;
    _bandNoise(scratch, start, end);
    var phase = _phase;
    for (var j = start, k = k0; j < end; j++, k++) {
      final s = _env(k) * (sine01(phase) + ng * scratch[j]);
      left[j] += s * gl;
      right[j] += s * gr;
      phase += inc - drop * k;
      if (phase >= 1.0) phase -= 1.0;
    }
    _phase = phase;
  }
}

/// One katydid: bursts of band-noise pulses.
final class KatydidVoice extends _PulseTrain {
  final double _duty;

  double _pulseHz = 1.0;
  int _pulseLen = 1;
  int _pulsePeriod = 1;
  double _norm = 0.0;
  double _gain = 0.0;

  /// The duty defaults to the recipe; only tests and ear rounds pass it.
  KatydidVoice({this._duty = ForestRecipe.katydidDuty});

  /// Takes the katydid's [traits]; the band noise reads [white] from
  /// [noisePos] on.
  void prepare(
    int sampleRate,
    KatydidTraits traits,
    NoiseTable white,
    int noisePos,
  ) {
    _prepareTrain(sampleRate, white, noisePos, traits.pan);
    _pulseHz = traits.pulseHz;
    _pulsePeriod = (sampleRate / _pulseHz).round();
    final len = (_duty * sampleRate / _pulseHz).round();
    _pulseLen = len > 8 ? len : 8;
    _band.set(BiquadType.bandPass, traits.hz, traits.q);
    _norm = ForestRecipe.bandNoiseNorm(traits.hz, traits.q, sampleRate);
  }

  /// Starts a burst of [seconds] at [level], [offset] frames into the next
  /// rendered block.
  void begin(int offset, double level, double seconds) {
    _gain = level * _norm;
    final pulses = (seconds * _pulseHz).floor();
    _start(offset, _pulseLen, _pulsePeriod, pulses > 1 ? pulses : 1);
  }

  @override
  void _pulseRun(
    Float32List left,
    Float32List right,
    Float32List scratch,
    int start,
    int end,
    int k0,
  ) {
    final gl = _gain * _panL, gr = _gain * _panR;
    _bandNoise(scratch, start, end);
    for (var j = start, k = k0; j < end; j++, k++) {
      final s = _env(k) * scratch[j];
      left[j] += s * gl;
      right[j] += s * gr;
    }
  }
}
