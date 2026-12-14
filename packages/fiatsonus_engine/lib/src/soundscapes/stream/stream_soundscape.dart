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
import 'stream_recipe.dart';
import 'stream_spots.dart';

/// The four sound layers of the stream.
enum StreamLayer { bed, gurgle, clusters, splashes }

/// Gurgle bubbles, bubble clusters and splashes at a few fixed spots over a
/// quiet pink bed, behind one distance low-pass and one reverb. Every recipe
/// number lives in [StreamRecipe].
final class StreamSoundscape implements Soundscape {
  final bool _bedOn;
  final bool _gurgleOn;
  final bool _clustersOn;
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
  GrainCloud _gurgleCloud = GrainCloud(Rng(0));
  Rng _gurgleRng = Rng(0);
  EventScheduler _clusterScheduler = EventScheduler(
    Rng(0),
    minSeconds: StreamRecipe.clusterGapMinSeconds,
    maxSeconds: StreamRecipe.clusterGapMaxSeconds,
  );
  Rng _clusterRng = Rng(0);
  GrainCloud _splashCloud = GrainCloud(Rng(0));
  Rng _splashRng = Rng(0);

  /// Start frames of the current cluster's bubbles not yet spawned,
  /// ascending; the first [_pendingCount] are valid.
  final Int32List _pending = Int32List(StreamRecipe.clusterMaxBubbles);
  int _pendingCount = 0;
  int _clusterSpot = 0;
  int _clustersStarted = 0;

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

  int _rate = 48000;

  bool _first = true;
  double _f = 0.0;
  double _s = 0.0;
  double _k = 0.0;
  double _d = 0.0;

  // Flow-derived values.
  double _gurgleRate = 0.0;
  double _bedLevel = 0.0;
  double _gapScale = 1.0;

  // Size-derived values.
  double _sizeShift = 1.0;
  double _bubbleMin = 0.0;
  double _bubbleMax = 0.0;
  double _bedCentre = 0.0;
  double _bedQ = 0.0;

  // Rockiness-derived values.
  double _splashRate = 0.0;
  int _clusterMax = StreamRecipe.clusterMinBubbles;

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
      _clustersOn = solo == null || solo.contains(StreamLayer.clusters),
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

  /// Clusters started since [prepare].
  int get clustersStarted => _clustersStarted;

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
    _rate = sampleRate;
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
    _gurgleCloud = GrainCloud(Rng(Rng.mix(seed, 3)))..prepare(sampleRate);
    _gurgleRng = Rng(Rng.mix(seed, 4));
    _clusterScheduler = EventScheduler(
      Rng(Rng.mix(seed, 5)),
      minSeconds: StreamRecipe.clusterGapMinSeconds,
      maxSeconds: StreamRecipe.clusterGapMaxSeconds,
    )..prepare(sampleRate);
    _clusterRng = Rng(Rng.mix(seed, 6));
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
    _pendingCount = 0;
    _clustersStarted = 0;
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
      _gapScale = StreamRecipe.clusterGapScale(f);
    }
    if (first || s != _s) {
      _s = s;
      _sizeShift = StreamRecipe.sizeShift(s);
      _bubbleMin = StreamRecipe.bubbleMinSeconds(s);
      _bubbleMax = StreamRecipe.bubbleMaxSeconds(s);
      _bedCentre = StreamRecipe.bedCentreHz(s);
      _bedQ = StreamRecipe.bedQ(s);
    }
    if (first || k != _k) {
      _k = k;
      _splashRate = StreamRecipe.splashRate(k);
      _clusterMax = StreamRecipe.clusterMaxCount(k);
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
    _spawnClusters(frames);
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

  /// Schedules this block's gurgle bubbles.
  void _spawnGurgle(int frames) {
    final rng = _gurgleRng;
    final cloud = _gurgleCloud..rate = _gurgleRate;
    for (
      var offset = cloud.nextStart(frames);
      offset >= 0;
      offset = cloud.nextStart(frames)
    ) {
      final spot = _spots.pick(rng.nextDouble());
      _drawn[StreamLayer.gurgle.index]++;
      _spawnBubble(rng, spot, offset, _gurgleOn && _passes(spot));
    }
  }

  /// Starts this block's cluster, if any, then spawns the due bubbles of the
  /// current cluster in start order. One cluster at a time: the shortest gap
  /// outlasts the longest window (recipe test).
  void _spawnClusters(int frames) {
    final rng = _clusterRng;
    final pending = _pending;
    final scheduler = _clusterScheduler..scale = _gapScale;
    for (
      var offset = scheduler.nextStart(frames);
      offset >= 0;
      offset = scheduler.nextStart(frames)
    ) {
      final count =
          StreamRecipe.clusterMinBubbles +
          rng.nextU32() % (_clusterMax - StreamRecipe.clusterMinBubbles + 1);
      final window = rng.range(
        StreamRecipe.clusterWindowMinSeconds,
        StreamRecipe.clusterWindowMaxSeconds,
      );
      _clusterSpot = _spots.pick(rng.nextDouble());
      for (var n = 0; n < count; n++) {
        final start = offset + (rng.nextDouble() * window * _rate).floor();
        var j = n;
        while (j > 0 && pending[j - 1] > start) {
          pending[j] = pending[j - 1];
          j--;
        }
        pending[j] = start;
      }
      _pendingCount = count;
      _clustersStarted++;
    }

    final count = _pendingCount;
    if (count == 0) return;
    final audible = _clustersOn && _passes(_clusterSpot);
    var due = 0;
    while (due < count && pending[due] < frames) {
      _drawn[StreamLayer.clusters.index]++;
      _spawnBubble(rng, _clusterSpot, pending[due], audible);
      due++;
    }
    for (var j = due; j < count; j++) {
      pending[j - due] = pending[j] - frames;
    }
    _pendingCount = count - due;
  }

  /// Draws one bubble's values from [rng] after its spot and, when
  /// [audible], starts it [offset] frames into the block: a sine rising from
  /// the spot's pitch.
  void _spawnBubble(Rng rng, int spot, int offset, bool audible) {
    final pitchR = rng.nextDouble();
    final sweep = rng.range(
      StreamRecipe.bubbleSweepMin,
      StreamRecipe.bubbleSweepMax,
    );
    final lengthR = rng.nextDouble();
    final level = rng.range(
      StreamRecipe.bubbleMinLevel,
      StreamRecipe.bubbleMaxLevel,
    );
    if (!audible) return;
    const spread = StreamRecipe.bubbleSpread;
    final f0 =
        StreamRecipe.spotCentreHz(_spots.pitch(spot)) *
        _sizeShift *
        (1 - spread) *
        powD((1 + spread) / (1 - spread), pitchR);
    final length = _bubbleMin + (_bubbleMax - _bubbleMin) * lengthR;
    final cap = length * StreamRecipe.grainAttackMaxShare;
    const attackMax = StreamRecipe.bubbleAttackSeconds;
    final attack = attackMax < cap ? attackMax : cap;
    _pool.spawnTone(
      f0,
      f0 * (sweep - 1) / length,
      attack,
      length - attack,
      StreamRecipe.bubbleGain * level * _spots.gain(spot),
      _spots.pan(spot),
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
    _pendingCount = 0;
  }
}
