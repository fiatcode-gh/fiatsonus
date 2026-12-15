import 'dart:math' as math;
import 'dart:typed_data';

import '../../core/engine_constants.dart';
import '../../core/param_set.dart';
import '../../core/param_spec.dart';
import '../../core/soundscape.dart';
import '../../primitives/biquad.dart';
import '../../primitives/block_ops.dart';
import '../../primitives/dsp_math.dart';
import '../../primitives/event_scheduler.dart';
import '../../primitives/grain_cloud.dart';
import '../../primitives/modulator.dart';
import '../../primitives/noise_table.dart';
import '../../primitives/reverb.dart';
import '../../primitives/rng.dart';
import '../../primitives/voice_pool.dart';
import '../common/bubble.dart';
import '../common/flutter_band.dart';
import 'pitch_run.dart';
import 'spot_emitter.dart';
import 'stream_recipe.dart';
import 'stream_spots.dart';

/// The sound layers of the stream.
enum StreamLayer { rush, gurgle, fizz, plops }

/// A gurgle of sine bubbles emitted at a few fixed spots, each with its own
/// walking rate and pitch runs, plus plops (a low slap followed by a few
/// rising bubbles) and a fizz of short noise grains, over a rush of three
/// fluttering noise bands, behind one distance low-pass and one reverb.
/// Every recipe number lives in [StreamRecipe].
final class StreamSoundscape implements Soundscape {
  /// Bubbles one plop can have pending: the first and every follower.
  static const int _pendingCapacity = 1 + StreamRecipe.plopMaxFollowers;

  final bool _rushOn;
  final bool _gurgleOn;
  final bool _fizzOn;
  final bool _plopsOn;

  /// The only spot whose grains sound; -1 = every spot.
  final int _spot;

  final ParamSet _params = ParamSet(StreamRecipe.params);
  final StreamSpots _spots = StreamSpots();
  final Int32List _drawn = Int32List(StreamLayer.values.length);

  late NoiseBank _noise;

  final FlutterBand _rushLow = _rushBand();
  final FlutterBand _rushMid = _rushBand();
  final FlutterBand _rushHigh = _rushBand();

  int _sampleRate = 48000;

  GrainCloud _fizzCloud = GrainCloud(Rng(0));
  Rng _fizzRng = Rng(0);

  EventScheduler _plopTimer = _plopScheduler(Rng(0));
  Rng _plopRng = Rng(0);
  int _plopsStarted = 0;

  /// The current plop's bubbles still to start, in start order: frames from
  /// the current block's start, pitch, level before the spot gain; all of
  /// spot [_pendingSpot]. One plop's bubbles are all due before the next
  /// plop starts (pinned by the recipe test), so one plop fills the lists.
  final Int32List _pendingStart = Int32List(_pendingCapacity);
  final Float64List _pendingPitch = Float64List(_pendingCapacity);
  final Float64List _pendingLevel = Float64List(_pendingCapacity);
  int _pendingCount = 0;
  int _pendingSpot = 0;

  /// Per spot, built for [StreamSpots.maxCount] spots in [prepare]: the
  /// bubble timer, the bubble value generator, the rate walk and the pitch
  /// run.
  List<SpotEmitter> _emitters = const [];
  List<Rng> _values = const [];
  List<Modulator> _walks = const [];
  List<PitchRun> _runs = const [];

  /// Bubble centre of each spot for the current size.
  final Float64List _centre = Float64List(StreamSpots.maxCount);

  final VoicePool _pool = VoicePool();
  final Reverb _reverb = Reverb();

  final Biquad _distanceLp = Biquad();

  final Float32List _tempL = Float32List(kBlockFrames);
  final Float32List _tempR = Float32List(kBlockFrames);
  final Float32List _busL = Float32List(kBlockFrames);
  final Float32List _busR = Float32List(kBlockFrames);
  final Float32List _wetL = Float32List(kBlockFrames);
  final Float32List _wetR = Float32List(kBlockFrames);

  bool _first = true;
  double _f = 0.0;
  double _s = 0.0;
  double _k = 0.0;
  double _d = 0.0;

  // Flow-derived values.
  double _gurgleRate = 0.0;
  double _fizzRate = 0.0;

  // Flow- and size-derived values.
  double _rushLevel = 0.0;

  // Size-derived values.
  double _rushShift = 0.0;
  double _sizeShift = 0.0;

  // Rockiness-derived values.
  double _plopGapScale = 0.0;
  double _walkDepth = 0.0;
  double _rushHighGain = 0.0;

  // Distance-derived values.
  double _send = 0.0;
  double _outputGain = 0.0;

  // Values reached at the end of the previous block.
  double _prevSend = 0.0;
  double _prevOutputGain = 0.0;

  /// [solo] null renders every layer; a set renders only those layers.
  /// [spot] null sounds the grains of every spot; an index sounds only that
  /// spot's grains. Every grain is drawn whatever the solo and spot, so
  /// stems and per-spot renders sum to the full render.
  StreamSoundscape({Set<StreamLayer>? solo, int? spot})
    : _rushOn = solo == null || solo.contains(StreamLayer.rush),
      _gurgleOn = solo == null || solo.contains(StreamLayer.gurgle),
      _fizzOn = solo == null || solo.contains(StreamLayer.fizz),
      _plopsOn = solo == null || solo.contains(StreamLayer.plops),
      _spot = spot ?? -1;

  @override
  String get id => 'stream';

  @override
  List<ParamSpec> get params => _params.specs;

  /// The fixed spots drawn by [prepare].
  StreamSpots get spots => _spots;

  /// Grains of [layer] drawn since [prepare], sounding or not; 0 for the
  /// rush.
  int grainsDrawn(StreamLayer layer) => _drawn[layer.index];

  /// Plops started since [prepare], sounding or not.
  int get plopsStarted => _plopsStarted;

  /// Grains stolen from the voice pool since construction.
  int get stolenVoices => _pool.stolenCount;

  @override
  int get activeVoices => _pool.activeCount;

  /// True when every filter state and the reverb memory are exactly 0.0 and
  /// no voice is active. Scans the reverb memory: diagnostics only, never
  /// called from render.
  bool get isQuiet =>
      _rushLow.isQuiet &&
      _rushMid.isQuiet &&
      _rushHigh.isQuiet &&
      _distanceLp.isQuiet &&
      _reverb.isQuiet &&
      _pool.activeCount == 0;

  @override
  void prepare(int sampleRate, int seed, NoiseBank noise) {
    _params.prepare(sampleRate);
    _noise = noise;
    _sampleRate = sampleRate;

    _spots.draw(Rng(Rng.mix(seed, 1)));
    _rushLow.prepare(sampleRate, Rng(Rng.mix(seed, 2)), noise.pink);
    _rushMid.prepare(sampleRate, Rng(Rng.mix(seed, 3)), noise.pink);
    _rushHigh.prepare(sampleRate, Rng(Rng.mix(seed, 4)), noise.white);
    const spots = StreamSpots.maxCount;
    _emitters = List<SpotEmitter>.generate(
      spots,
      (s) => SpotEmitter(
        Rng(Rng.mix(seed, 100 + s)),
        regularity: StreamRecipe.gurgleRegularity,
      )..prepare(sampleRate),
      growable: false,
    );
    _values = List<Rng>.generate(
      spots,
      (s) => Rng(Rng.mix(seed, 200 + s)),
      growable: false,
    );
    _walks = List<Modulator>.generate(
      spots,
      (s) => Modulator(
        Rng(Rng.mix(seed, 300 + s)),
        minHz: StreamRecipe.spotWalkMinHz,
        maxHz: StreamRecipe.spotWalkMaxHz,
      )..prepare(sampleRate),
      growable: false,
    );
    final limit = math.log(StreamRecipe.pitchRunRatio);
    _runs = List<PitchRun>.generate(
      spots,
      (_) => PitchRun(limit, StreamRecipe.gurgleFreeShare),
      growable: false,
    );
    _plopTimer = _plopScheduler(Rng(Rng.mix(seed, 5)))..prepare(sampleRate);
    _plopRng = Rng(Rng.mix(seed, 6));
    _fizzCloud = GrainCloud(Rng(Rng.mix(seed, 7)))..prepare(sampleRate);
    _fizzRng = Rng(Rng.mix(seed, 8));

    _distanceLp.prepare(sampleRate);
    _reverb.prepare(sampleRate);
    _pool.prepare(sampleRate);

    _drawn.fillRange(0, _drawn.length, 0);
    _plopsStarted = 0;
    _pendingCount = 0;
    _first = true;
  }

  @override
  void setParam(String id, double value) => _params.set(id, value);

  @override
  void render(Float32List left, Float32List right, int frames) {
    _params.advance();
    final f = _params.value(StreamRecipe.flowIndex);
    final s = _params.value(StreamRecipe.sizeIndex);
    final k = _params.value(StreamRecipe.rockinessIndex);
    final d = _params.value(StreamRecipe.distanceIndex);
    final first = _first;

    final flowChanged = first || f != _f;
    final sizeChanged = first || s != _s;
    if (flowChanged) {
      _f = f;
      _gurgleRate = StreamRecipe.gurgleRate(f);
      _fizzRate = StreamRecipe.fizzRate(f);
    }
    if (sizeChanged) {
      _s = s;
      for (var i = 0; i < _spots.count; i++) {
        _centre[i] = StreamRecipe.gurgleCentreHz(_spots.pitch(i), s);
      }
      _rushShift = StreamRecipe.rushShift(s);
      _sizeShift = StreamRecipe.sizeShift(s);
    }
    if (flowChanged || sizeChanged) {
      _rushLevel = StreamRecipe.rushLevel(f, s);
    }
    if (first || k != _k) {
      _k = k;
      _plopGapScale = StreamRecipe.plopGapScale(k);
      _walkDepth = StreamRecipe.walkDepth(k);
      _rushHighGain = StreamRecipe.rushHighGain(k);
    }
    if (first || d != _d) {
      _d = d;
      _send = StreamRecipe.reverbSend(d);
      _outputGain = StreamRecipe.outputGain(d);
      _distanceLp.set(
        BiquadType.lowPass,
        StreamRecipe.distanceLowPassHz(d),
        StreamRecipe.lowPassQ,
      );
    }

    if (first) {
      _prevSend = _send;
      _prevOutputGain = _outputGain;
      _first = false;
    }

    final busL = _busL;
    final busR = _busR;
    clearBlock(busL, frames);
    clearBlock(busR, frames);

    _renderRush(frames);
    _spawnGurgle(frames);
    _spawnPlops(frames);
    _spawnFizz(frames);
    _pool.render(busL, busR, frames);

    _distanceLp.processStereo(busL, busR, frames);

    final wetL = _wetL;
    final wetR = _wetR;
    clearBlock(wetL, frames);
    clearBlock(wetR, frames);
    _reverb.process(
      busL,
      busR,
      wetL,
      wetR,
      frames,
      _prevSend,
      _send,
      StreamRecipe.wetGain,
    );

    final dg = (_outputGain - _prevOutputGain) / frames;
    var gain = _prevOutputGain;
    for (var i = 0; i < frames; i++) {
      gain += dg;
      left[i] += (busL[i] + wetL[i]) * gain;
      right[i] += (busR[i] + wetR[i]) * gain;
    }

    _prevSend = _send;
    _prevOutputGain = _outputGain;
  }

  /// Builds the plop timer with the unscaled plop gaps.
  static EventScheduler _plopScheduler(Rng rng) => EventScheduler(
    rng,
    minSeconds: StreamRecipe.plopMinGapSeconds,
    maxSeconds: StreamRecipe.plopMaxGapSeconds,
  );

  /// Builds one rush band with the rush walk rates.
  static FlutterBand _rushBand() => FlutterBand(
    slowMinHz: StreamRecipe.rushSlowMinHz,
    slowMaxHz: StreamRecipe.rushSlowMaxHz,
    fastMinHz: StreamRecipe.rushFastMinHz,
    fastMaxHz: StreamRecipe.rushFastMaxHz,
  );

  /// Sets and renders the three rush bands into the bus, each exactly once
  /// per block; at level 0 when the rush is not in the solo, so their walks
  /// still advance.
  void _renderRush(int frames) {
    final level = _rushOn ? _rushLevel : 0.0;
    _rushLow.setBand(
      StreamRecipe.rushLowHz * _rushShift,
      StreamRecipe.rushLowQ,
    );
    _rushMid.setBand(
      StreamRecipe.rushMidHz * math.sqrt(_rushShift),
      StreamRecipe.rushMidQ,
    );
    _rushHigh.setBand(StreamRecipe.rushHighHz, StreamRecipe.rushHighQ);
    _renderBand(_rushLow, frames, level);
    _renderBand(_rushMid, frames, level);
    _renderBand(_rushHigh, frames, level * _rushHighGain);
  }

  void _renderBand(FlutterBand band, int frames, double level) => band.render(
    _tempL,
    _tempR,
    _busL,
    _busR,
    frames,
    level,
    StreamRecipe.rushSlowDepth,
    StreamRecipe.rushFastDepth,
  );

  /// Whether grains of [spot] sound.
  bool _passes(int spot) => _spot < 0 || spot == _spot;

  /// Schedules this block's gurgle bubbles spot by spot, in index order:
  /// advances each spot's rate walk, sets its rate and drains its timer.
  /// Every bubble draws all six values and steps the pitch run whether or
  /// not it sounds.
  void _spawnGurgle(int frames) {
    const gurgle = StreamLayer.gurgle;
    for (var i = 0; i < _spots.count; i++) {
      final walk = _walks[i].next();
      final emitter = _emitters[i]
        ..rate = _gurgleRate * _spots.share(i) * (1 + _walkDepth * walk);
      final rng = _values[i];
      final run = _runs[i];
      final audible = _gurgleOn && _passes(i);
      for (
        var offset = emitter.nextStart(frames);
        offset >= 0;
        offset = emitter.nextStart(frames)
      ) {
        final modeR = rng.nextDouble();
        final pitchR = rng.nextDouble();
        final flipR = rng.nextDouble();
        final riseGateR = rng.nextDouble();
        final riseR = rng.nextDouble();
        final levelR = rng.nextDouble();
        final x = run.next(modeR, pitchR, flipR);
        final xi = riseGateR < StreamRecipe.bubbleRiseGate
            ? 0.0
            : StreamRecipe.bubbleRiseMax * riseR;
        final f0 = _centre[i] * math.exp(x);
        final level = StreamRecipe.bubbleLevel(levelR, f0);
        _drawn[gurgle.index]++;
        if (!audible) continue;
        _spawnBubble(
          f0,
          xi,
          StreamRecipe.bubbleGain * level * _spots.gain(i),
          _spots.pan(i),
          offset,
        );
      }
    }
  }

  /// Starts a sine bubble at [f0] Hz [offset] frames into the block, ringing
  /// as long as [Bubble] gives (capped at `bubbleMaxSeconds`) and rising at
  /// `xi × damping × f0` Hz/s.
  void _spawnBubble(
    double f0,
    double xi,
    double level,
    double pan,
    int offset,
  ) {
    final d = Bubble.damping(f0);
    final length = Bubble.seconds(f0, 1.0, StreamRecipe.bubbleMaxSeconds);
    final attack = math.min(
      StreamRecipe.bubbleAttackSeconds,
      length * StreamRecipe.grainAttackMaxShare,
    );
    _pool.spawnTone(
      f0,
      xi * d * f0,
      attack,
      length - attack,
      level,
      pan,
      offset,
    );
  }

  /// Starts this block's plops and spawns the plop bubbles falling due in
  /// it. Every plop draws all its values at its start, followers beyond its
  /// count included, whether or not it sounds.
  void _spawnPlops(int frames) {
    const plops = StreamLayer.plops;
    final rng = _plopRng;
    final white = _noise.white;
    final rate = _sampleRate;
    final timer = _plopTimer..scale = _plopGapScale;
    for (
      var offset = timer.nextStart(frames);
      offset >= 0;
      offset = timer.nextStart(frames)
    ) {
      final spot = _spots.pick(rng.nextDouble());
      final freqR = rng.nextDouble();
      final q = rng.range(StreamRecipe.plopSlapMinQ, StreamRecipe.plopSlapMaxQ);
      final length = rng.range(
        StreamRecipe.plopSlapMinSeconds,
        StreamRecipe.plopSlapMaxSeconds,
      );
      final attack = rng.range(
        StreamRecipe.plopSlapMinAttack,
        StreamRecipe.plopSlapMaxAttack,
      );
      final level = rng.range(
        StreamRecipe.plopMinLevel,
        StreamRecipe.plopMaxLevel,
      );
      final channel = rng.nextU32() & 1;
      final position = rng.nextU32() % white.length;
      var delay = rng.range(
        StreamRecipe.plopFirstMinDelay,
        StreamRecipe.plopFirstMaxDelay,
      );
      final firstPitchR = rng.nextDouble();
      final followers = 1 + rng.nextU32() % StreamRecipe.plopMaxFollowers;

      var raw =
          (StreamRecipe.plopBubbleBaseHz +
              StreamRecipe.plopBubbleSpanHz * firstPitchR) *
          _sizeShift;
      var bubbleLevel = StreamRecipe.plopGain * StreamRecipe.plopBubbleRatio;
      _pendingSpot = spot;
      _pendingCount = 1 + followers;
      for (var j = 0; j < _pendingCapacity; j++) {
        if (j > 0) {
          delay += rng.range(
            StreamRecipe.plopFollowMinDelay,
            StreamRecipe.plopFollowMaxDelay,
          );
          raw *= rng.range(StreamRecipe.plopStepMin, StreamRecipe.plopStepMax);
          bubbleLevel *= StreamRecipe.plopStepLevel;
        }
        _pendingStart[j] = offset + (delay * rate).floor();
        _pendingPitch[j] = StreamRecipe.capPitch(
          raw,
          StreamRecipe.plopBubbleRise,
        );
        _pendingLevel[j] = bubbleLevel;
      }

      _plopsStarted++;
      _drawn[plops.index]++;
      if (!(_plopsOn && _passes(spot))) continue;
      _pool.spawn(
        white,
        channel,
        position,
        BiquadType.bandPass,
        StreamRecipe.plopSlapBaseHz * powD(StreamRecipe.plopSlapSpan, freqR),
        q,
        attack,
        length - attack,
        level * StreamRecipe.plopGain * _spots.gain(spot),
        _spots.pan(spot),
        offset,
      );
    }

    final spot = _pendingSpot;
    final audible = _plopsOn && _passes(spot);
    var due = 0;
    while (due < _pendingCount && _pendingStart[due] < frames) {
      _drawn[plops.index]++;
      if (audible) {
        _spawnBubble(
          _pendingPitch[due],
          StreamRecipe.plopBubbleRise,
          _pendingLevel[due] * _spots.gain(spot),
          _spots.pan(spot),
          _pendingStart[due],
        );
      }
      due++;
    }
    final left = _pendingCount - due;
    for (var j = 0; j < left; j++) {
      _pendingStart[j] = _pendingStart[due + j] - frames;
      _pendingPitch[j] = _pendingPitch[due + j];
      _pendingLevel[j] = _pendingLevel[due + j];
    }
    _pendingCount = left;
  }

  /// Schedules this block's fizz grains.
  void _spawnFizz(int frames) {
    final rng = _fizzRng;
    final white = _noise.white;
    final cloud = _fizzCloud..rate = _fizzRate;
    for (
      var offset = cloud.nextStart(frames);
      offset >= 0;
      offset = cloud.nextStart(frames)
    ) {
      final spot = _spots.pick(rng.nextDouble());
      final freqR = rng.nextDouble();
      final q = rng.range(StreamRecipe.fizzMinQ, StreamRecipe.fizzMaxQ);
      final length = rng.range(
        StreamRecipe.fizzMinSeconds,
        StreamRecipe.fizzMaxSeconds,
      );
      final level = rng.range(
        StreamRecipe.fizzMinLevel,
        StreamRecipe.fizzMaxLevel,
      );
      final channel = rng.nextU32() & 1;
      final position = rng.nextU32() % white.length;
      _drawn[StreamLayer.fizz.index]++;
      if (!(_fizzOn && _passes(spot))) continue;
      final attack = math.min(
        StreamRecipe.fizzAttackSeconds,
        length * StreamRecipe.grainAttackMaxShare,
      );
      _pool.spawn(
        white,
        channel,
        position,
        BiquadType.bandPass,
        StreamRecipe.fizzMinHz * powD(StreamRecipe.fizzSpan, freqR),
        q,
        attack,
        length - attack,
        level * StreamRecipe.fizzGain * _spots.gain(spot),
        _spots.pan(spot),
        offset,
      );
    }
  }

  @override
  void reset() {
    _rushLow.reset();
    _rushMid.reset();
    _rushHigh.reset();
    _distanceLp.reset();
    _reverb.reset();
    _pool.reset();
    _pendingCount = 0;
  }
}
