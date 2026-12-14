import 'dart:typed_data';

import '../core/engine_constants.dart';
import 'biquad.dart';
import 'dsp_math.dart';
import 'envelope.dart';
import 'noise_table.dart';
import 'panner.dart';

/// Frames over which a stolen voice fades to zero.
const int _stealFade = 64;

/// Highest tone pitch as a fraction of the sample rate.
const double _toneMaxInc = 0.45;

/// `sin(2πp)` for `p` in `[0, 1)` within 0.0011: a parabola sharpened by one
/// correction term. Pure arithmetic, so every platform renders the same.
@pragma('vm:prefer-inline')
double _sine01(double p) {
  final u = p < 0.5 ? p : p - 1.0;
  final z = 2.0 * u;
  final y = 4.0 * z * (1.0 - z.abs());
  return y + 0.225 * (y * y.abs() - y);
}

/// One grain: a mono noise table read through one filter, or a rising sine
/// with no filter, either through one envelope, panned into the stereo mix.
final class Voice {
  final Biquad filter = Biquad();
  final Envelope envelope = Envelope();
  NoiseTable? table;
  int channel = 0;
  int position = 0;
  double gainL = 0.0;
  double gainR = 0.0;

  /// Plays a sine instead of [table].
  bool tone = false;

  /// Sine phase in cycles, `[0, 1)`.
  double phase = 0.0;

  /// Phase advance per frame, in cycles.
  double inc = 0.0;

  /// Growth of [inc] per frame while it is below [_toneMaxInc].
  double incStep = 0.0;

  /// Frames still to wait before the first rendered frame.
  int start = 0;

  /// Has not rendered a frame yet; never a steal candidate.
  bool unrendered = false;
  bool active = false;

  /// Writes the sine (tone) or reads and filters [table] (noise) into
  /// `scratch[from..to)`, then envelopes it.
  void _shape(Float32List scratch, int from, int to) {
    if (tone) {
      var p = phase, d = inc;
      final step = incStep;
      for (var i = from; i < to; i++) {
        scratch[i] = _sine01(p);
        p += d;
        if (p >= 1.0) p -= 1.0;
        if (d < _toneMaxInc) d += step;
      }
      phase = p;
      inc = d;
    } else {
      position = table!.readMono(scratch, channel, position, from, to);
      filter.processMono(scratch, from, to);
    }
    envelope.process(scratch, from, to);
  }
}

/// Fixed set of grain voices with quietest-voice stealing. Every voice stops
/// on a zero (S7): its envelope ends at 0, and a stolen voice fades to 0 first.
final class VoicePool {
  final List<Voice> _voices;
  final Float32List _scratch = Float32List(kBlockFrames);
  final Float32List _accL = Float32List(kBlockFrames);
  final Float32List _accR = Float32List(kBlockFrames);

  /// Frames of pending steal-fade audio at the head of [_accL]/[_accR].
  int _accFrames = 0;
  int _active = 0;
  int _stolen = 0;
  int _rate = 48000;

  /// [capacity] must be 1..[kMaxVoices], else [ArgumentError].
  VoicePool({int capacity = kMaxVoices})
    : _voices = capacity >= 1 && capacity <= kMaxVoices
          ? List<Voice>.generate(capacity, (_) => Voice(), growable: false)
          : throw ArgumentError.value(
              capacity,
              'capacity',
              'must be 1..$kMaxVoices',
            );

  void prepare(int sampleRate) {
    _rate = sampleRate;
    for (var i = 0; i < _voices.length; i++) {
      final v = _voices[i];
      v.filter.prepare(sampleRate);
      v.envelope.prepare(sampleRate);
    }
    reset();
  }

  int get capacity => _voices.length;

  /// Voices that are scheduled or sounding.
  int get activeCount => _active;

  /// Voices stolen since construction.
  int get stolenCount => _stolen;

  /// Schedules a grain [offset] frames from the first frame of the next
  /// [render] call; the offset is kept across shorter calls.
  void spawn(
    NoiseTable table,
    int channel,
    int tablePos,
    BiquadType filterType,
    double freqHz,
    double q,
    double attackSeconds,
    double decaySeconds,
    double level,
    double pan,
    int offset,
  ) {
    final ch = channel & 1;
    final pos = tablePos % table.length;
    final voice = _claim(attackSeconds, decaySeconds, level, pan, offset);
    if (voice == null) return;
    voice
      ..tone = false
      ..table = table
      ..channel = ch
      ..position = pos;
    voice.filter
      ..reset()
      ..set(filterType, freqHz, q);
  }

  /// Schedules a sine grain [offset] frames into the next [render] call: it
  /// starts at [freqHz] (clamped 20 Hz..0.45 × rate, NaN → 20 Hz) and rises
  /// linearly by [riseHzPerSecond] (clamped 0..1e6, NaN → 0) until it reaches
  /// 0.45 × rate. No filter. Envelope, level, pan, offset and stealing as [spawn].
  void spawnTone(
    double freqHz,
    double riseHzPerSecond,
    double attackSeconds,
    double decaySeconds,
    double level,
    double pan,
    int offset,
  ) {
    final rate = _rate;
    final f = clampD(freqHz, 20.0, _toneMaxInc * rate);
    final rise = clampD(riseHzPerSecond, 0.0, 1e6);
    final voice = _claim(attackSeconds, decaySeconds, level, pan, offset);
    if (voice == null) return;
    voice
      ..tone = true
      ..table = null
      ..phase = 0.0
      ..inc = f / rate
      ..incStep = rise / (rate * rate);
  }

  /// Claims a free voice, or steals the quietest rendered one (fading it out
  /// first), and sets its pan, start and envelope. Null when every voice is
  /// still unrendered.
  Voice? _claim(
    double attackSeconds,
    double decaySeconds,
    double level,
    double pan,
    int offset,
  ) {
    final attack = clampD(attackSeconds, 0.0005, 1.0);
    final decay = clampD(decaySeconds, 0.001, 10.0);
    final lvl = clampD(level, 0.0, 4.0);
    var start = offset < 0
        ? 0
        : (offset > kBlockFrames - 1 ? kBlockFrames - 1 : offset);

    Voice? voice;
    final voices = _voices;
    for (var i = 0; i < voices.length; i++) {
      if (!voices[i].active) {
        voice = voices[i];
        break;
      }
    }
    if (voice == null) {
      for (var i = 0; i < voices.length; i++) {
        final v = voices[i];
        if (v.unrendered) continue;
        if (voice == null || v.envelope.value < voice.envelope.value) {
          voice = v;
        }
      }
      if (voice == null) return null;
      start = start > _stealFade ? start : _stealFade;
      _fadeOut(voice, start);
      _stolen++;
    } else {
      _active++;
    }

    voice
      ..gainL = Panner.left(pan)
      ..gainR = Panner.right(pan)
      ..start = start
      ..unrendered = true
      ..active = true;
    voice.envelope
      ..begin(0.0)
      ..lineTo(lvl, attack)
      ..expTo(lvl * Envelope.floor, decay);
    return voice;
  }

  /// Renders the stolen [voice] for frames `0..k` into the accumulators,
  /// fading the last [_stealFade] of them from 1 to 0 on frame `k - 1`.
  void _fadeOut(Voice voice, int k) {
    final remaining = voice.envelope.remainingFrames;
    final end = k < remaining ? k : remaining;
    if ((voice.tone || voice.table != null) && end > 0) {
      final scratch = _scratch;
      voice._shape(scratch, 0, end);
      final accL = _accL, accR = _accR;
      final gl = voice.gainL, gr = voice.gainR;
      final fadeStart = k - _stealFade;
      for (var i = 0; i < end; i++) {
        final f = i < fadeStart ? 1.0 : (k - 1 - i) / (_stealFade - 1);
        final s = scratch[i] * f;
        accL[i] += s * gl;
        accR[i] += s * gr;
      }
    }
    if (k > _accFrames) _accFrames = k;
  }

  /// Adds every active voice into the first [frames] samples of [left] and
  /// [right]. A voice whose start lies beyond [frames], and steal-fade audio
  /// beyond [frames], wait for the next call.
  void render(Float32List left, Float32List right, int frames) {
    final scratch = _scratch;
    final voices = _voices;
    var active = 0;
    for (var n = 0; n < voices.length; n++) {
      final v = voices[n];
      if (!v.active) continue;
      if (v.start >= frames) {
        v.start -= frames;
        active++;
        continue;
      }
      final from = v.start;
      final remaining = v.envelope.remainingFrames;
      final to = from + remaining < frames ? from + remaining : frames;
      if ((v.tone || v.table != null) && from < to) {
        v._shape(scratch, from, to);
        final gl = v.gainL, gr = v.gainR;
        for (var i = from; i < to; i++) {
          final s = scratch[i];
          left[i] += s * gl;
          right[i] += s * gr;
        }
      }
      v.start = 0;
      v.unrendered = false;
      if (v.envelope.isDone) {
        v
          ..active = false
          ..tone = false
          ..table = null;
      } else {
        active++;
      }
    }
    final pending = _accFrames;
    if (pending > 0) {
      final n = pending < frames ? pending : frames;
      final accL = _accL, accR = _accR;
      for (var i = 0; i < n; i++) {
        left[i] += accL[i];
        right[i] += accR[i];
      }
      final rest = pending - n;
      for (var i = 0; i < rest; i++) {
        accL[i] = accL[i + n];
        accR[i] = accR[i + n];
      }
      accL.fillRange(rest, pending, 0.0);
      accR.fillRange(rest, pending, 0.0);
      _accFrames = rest;
    }
    _active = active;
  }

  /// Silences every voice and clears the accumulators.
  void reset() {
    for (var i = 0; i < _voices.length; i++) {
      final v = _voices[i]
        ..active = false
        ..unrendered = false
        ..start = 0
        ..tone = false
        ..table = null;
      v.envelope.reset();
      v.filter.reset();
    }
    _scratch.fillRange(0, kBlockFrames, 0.0);
    _accL.fillRange(0, kBlockFrames, 0.0);
    _accR.fillRange(0, kBlockFrames, 0.0);
    _accFrames = 0;
    _active = 0;
  }
}
