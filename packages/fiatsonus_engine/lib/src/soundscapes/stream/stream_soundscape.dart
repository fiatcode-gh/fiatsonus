import 'dart:math' as math;
import 'dart:typed_data';

import '../../core/engine_constants.dart';
import '../../core/param_set.dart';
import '../../core/param_spec.dart';
import '../../core/soundscape.dart';
import '../../primitives/biquad.dart';
import '../../primitives/block_ops.dart';
import '../../primitives/dsp_math.dart';
import '../../primitives/grain_cloud.dart';
import '../../primitives/modulator.dart';
import '../../primitives/noise_table.dart';
import '../../primitives/reverb.dart';
import '../../primitives/rng.dart';
import '../../primitives/voice_pool.dart';
import '../common/bubble.dart';
import 'pitch_run.dart';
import 'spot_emitter.dart';
import 'stream_recipe.dart';
import 'stream_spots.dart';

/// The sound layers of the stream.
enum StreamLayer { bed, gurgle, splashes }

/// A gurgle of sine bubbles emitted at a few fixed spots, each with its own
/// walking rate and pitch runs, plus splashes, over a quiet pink bed, behind
/// one distance low-pass and one reverb. Every recipe number lives in
/// [StreamRecipe].
final class StreamSoundscape implements Soundscape {
  final bool _bedOn;
  final bool _gurgleOn;
  final bool _splashesOn;

  /// The only spot whose grains sound; -1 = every spot.
  final int _spot;

  final ParamSet _params = ParamSet(StreamRecipe.params);
  final StreamSpots _spots = StreamSpots();
  final Int32List _drawn = Int32List(StreamLayer.values.length);

  late NoiseBank _noise;
  int _pinkPos = 0;

  Modulator _centreWalk = Modulator(Rng(0), minHz: 1, maxHz: 1);
  Modulator _gainWalkA = Modulator(Rng(0), minHz: 1, maxHz: 1);
  Modulator _gainWalkB = Modulator(Rng(0), minHz: 1, maxHz: 1);
  GrainCloud _splashCloud = GrainCloud(Rng(0));
  Rng _splashRng = Rng(0);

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

  final Biquad _bedBp = Biquad();
  final Biquad _bedLp = Biquad();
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
  double _bedLevel = 0.0;

  // Size-derived values.
  double _bedCentre = 0.0;
  double _bedQ = 0.0;

  // Rockiness-derived values.
  double _splashRate = 0.0;
  double _walkDepth = 0.0;

  // Distance-derived values.
  double _send = 0.0;
  double _outputGain = 0.0;

  // Values reached at the end of the previous block.
  double _prevSend = 0.0;
  double _prevOutputGain = 0.0;
  double _bedGain = 0.0;

  /// [solo] null renders every layer; a set renders only those layers.
  /// [spot] null sounds the grains of every spot; an index sounds only that
  /// spot's grains. Every grain is drawn whatever the solo and spot, so
  /// stems and per-spot renders sum to the full render.
  StreamSoundscape({Set<StreamLayer>? solo, int? spot})
    : _bedOn = solo == null || solo.contains(StreamLayer.bed),
      _gurgleOn = solo == null || solo.contains(StreamLayer.gurgle),
      _splashesOn = solo == null || solo.contains(StreamLayer.splashes),
      _spot = spot ?? -1;

  @override
  String get id => 'stream';

  @override
  List<ParamSpec> get params => _params.specs;

  /// The fixed spots drawn by [prepare].
  StreamSpots get spots => _spots;

  /// Grains of [layer] drawn since [prepare], sounding or not; 0 for the
  /// bed.
  int grainsDrawn(StreamLayer layer) => _drawn[layer.index];

  /// Grains stolen from the voice pool since construction.
  int get stolenVoices => _pool.stolenCount;

  @override
  int get activeVoices => _pool.activeCount;

  /// True when every filter state and the reverb memory are exactly 0.0 and
  /// no voice is active. Scans the reverb memory: diagnostics only, never
  /// called from render.
  bool get isQuiet =>
      _bedBp.isQuiet &&
      _bedLp.isQuiet &&
      _distanceLp.isQuiet &&
      _reverb.isQuiet &&
      _pool.activeCount == 0;

  @override
  void prepare(int sampleRate, int seed, NoiseBank noise) {
    _params.prepare(sampleRate);
    _noise = noise;

    _spots.draw(Rng(Rng.mix(seed, 1)));
    final bedRng = Rng(Rng.mix(seed, 2));
    _pinkPos = bedRng.nextU32() % noise.pink.length;
    _centreWalk = Modulator(
      bedRng,
      minHz: StreamRecipe.bedWalkMinHz,
      maxHz: StreamRecipe.bedWalkMaxHz,
    )..prepare(sampleRate);
    _gainWalkA = Modulator(
      bedRng,
      minHz: StreamRecipe.bedGainWalkAMinHz,
      maxHz: StreamRecipe.bedGainWalkAMaxHz,
    )..prepare(sampleRate);
    _gainWalkB = Modulator(
      bedRng,
      minHz: StreamRecipe.bedGainWalkBMinHz,
      maxHz: StreamRecipe.bedGainWalkBMaxHz,
    )..prepare(sampleRate);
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
    _splashCloud = GrainCloud(Rng(Rng.mix(seed, 7)))..prepare(sampleRate);
    _splashRng = Rng(Rng.mix(seed, 8));

    _bedBp.prepare(sampleRate);
    _bedLp.prepare(sampleRate);
    _distanceLp.prepare(sampleRate);
    _bedLp.set(
      BiquadType.lowPass,
      StreamRecipe.bedLowPassHz,
      StreamRecipe.lowPassQ,
    );
    _reverb.prepare(sampleRate);
    _pool.prepare(sampleRate);

    _drawn.fillRange(0, _drawn.length, 0);
    _bedGain = 0.0;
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

    if (first || f != _f) {
      _f = f;
      _gurgleRate = StreamRecipe.gurgleRate(f);
      _bedLevel = StreamRecipe.bedLevel(f);
    }
    if (first || s != _s) {
      _s = s;
      for (var i = 0; i < _spots.count; i++) {
        _centre[i] = StreamRecipe.gurgleCentreHz(_spots.pitch(i), s);
      }
      _bedCentre = StreamRecipe.bedCentreHz(s);
      _bedQ = StreamRecipe.bedQ(s);
    }
    if (first || k != _k) {
      _k = k;
      _splashRate = StreamRecipe.splashRate(k);
      _walkDepth = StreamRecipe.walkDepth(k);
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

    var bedGain = 0.0;
    var walk = 0.0;
    if (_bedOn) {
      walk = _centreWalk.next();
      _gainWalkA.next();
      _gainWalkB.next();
      bedGain = _gainWalkB.modulate(
        _gainWalkA.modulate(_bedLevel, StreamRecipe.bedGainWalkADepth),
        StreamRecipe.bedGainWalkBDepth,
      );
    }

    if (first) {
      _prevSend = _send;
      _prevOutputGain = _outputGain;
      _bedGain = bedGain;
      _first = false;
    }

    final busL = _busL;
    final busR = _busR;
    clearBlock(busL, frames);
    clearBlock(busR, frames);

    if (_bedOn) {
      final tempL = _tempL;
      final tempR = _tempR;
      _bedBp.set(
        BiquadType.bandPass,
        _bedCentre * (1 + StreamRecipe.bedWalkSpan * walk),
        _bedQ,
      );
      _pinkPos = _noise.pink.read(tempL, tempR, _pinkPos, frames, 1.0);
      _bedBp.processStereo(tempL, tempR, frames);
      _bedLp.processStereo(tempL, tempR, frames);
      addRamp(tempL, busL, frames, _bedGain, bedGain);
      addRamp(tempR, busR, frames, _bedGain, bedGain);
      _bedGain = bedGain;
    }

    _spawnGurgle(frames);
    _spawnSplashes(frames);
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

  /// Schedules this block's splashes.
  void _spawnSplashes(int frames) {
    final rng = _splashRng;
    final white = _noise.white;
    final cloud = _splashCloud..rate = _splashRate;
    for (
      var offset = cloud.nextStart(frames);
      offset >= 0;
      offset = cloud.nextStart(frames)
    ) {
      final spot = _spots.pick(rng.nextDouble());
      final freqR = rng.nextDouble();
      final q = rng.range(StreamRecipe.splashMinQ, StreamRecipe.splashMaxQ);
      final length = rng.range(
        StreamRecipe.splashMinSeconds,
        StreamRecipe.splashMaxSeconds,
      );
      final attack = rng.range(
        StreamRecipe.splashMinAttack,
        StreamRecipe.splashMaxAttack,
      );
      final level = rng.range(
        StreamRecipe.splashMinLevel,
        StreamRecipe.splashMaxLevel,
      );
      final channel = rng.nextU32() & 1;
      final position = rng.nextU32() % white.length;
      _drawn[StreamLayer.splashes.index]++;
      if (!(_splashesOn && _passes(spot))) continue;
      _pool.spawn(
        white,
        channel,
        position,
        BiquadType.bandPass,
        StreamRecipe.splashBaseHz * powD(StreamRecipe.splashSpanFactor, freqR),
        q,
        attack,
        length - attack,
        StreamRecipe.splashGain * level * _spots.gain(spot),
        _spots.pan(spot),
        offset,
      );
    }
  }

  @override
  void reset() {
    _bedBp.reset();
    _bedLp.reset();
    _distanceLp.reset();
    _reverb.reset();
    _pool.reset();
  }
}
