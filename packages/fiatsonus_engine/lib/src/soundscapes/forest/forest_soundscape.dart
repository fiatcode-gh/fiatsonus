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
import '../../primitives/rng.dart';
import '../../primitives/voice_pool.dart';
import 'forest_chorus.dart';
import 'forest_individuals.dart';
import 'forest_recipe.dart';
import 'forest_voice.dart';

/// The sound layers of the forest.
enum ForestLayer { air, leaves, rustle, crickets, katydids }

/// A night chorus of crickets and katydids, each a fixed individual with
/// its own place, pitch and tempo, over a low air bed, leaves moving with a
/// slow wind walk and, in strong gusts, rustle grains. No reverb and no
/// distance stage: distance acts through each individual's gain.
/// Every recipe number lives in [ForestRecipe].
final class ForestSoundscape implements Soundscape {
  static const int _insectsIndex = 0;
  static const int _warmthIndex = 1;
  static const int _windIndex = 2;
  static const int _crickets = ForestRecipe.cricketSlots;
  static const int _katydids = ForestRecipe.katydidSlots;

  final bool _airOn;
  final bool _leavesOn;
  final bool _rustleOn;
  final bool _cricketsOn;
  final bool _katydidsOn;

  /// The only cricket / katydid slot that sounds; -1 = every slot.
  final int _cricket;
  final int _katydid;

  final ParamSet _params = ParamSet(ForestRecipe.params);

  late NoiseBank _noise;
  late ForestIndividuals _individuals;
  late ForestChorus _chorus;

  int _airPos = 0;
  int _leavesPos = 0;
  Modulator _walk = Modulator(Rng(0), minHz: 1, maxHz: 1);
  GrainCloud _rustleCloud = GrainCloud(Rng(0));
  Rng _rustleRng = Rng(0);

  final List<CricketVoice> _cricketVoices = List<CricketVoice>.generate(
    _crickets,
    (_) => CricketVoice(),
    growable: false,
  );
  final List<KatydidVoice> _katydidVoices = List<KatydidVoice>.generate(
    _katydids,
    (_) => KatydidVoice(),
    growable: false,
  );
  List<Modulator> _wobbles = const [];

  final VoicePool _pool = VoicePool(capacity: ForestRecipe.rustleVoices);
  final Biquad _airLp = Biquad();
  final Biquad _leavesBp = Biquad();

  final Float32List _tempL = Float32List(kBlockFrames);
  final Float32List _tempR = Float32List(kBlockFrames);
  final Float32List _busL = Float32List(kBlockFrames);
  final Float32List _busR = Float32List(kBlockFrames);
  final Float32List _scratch = Float32List(kBlockFrames);

  /// Leaves level reached at the end of the previous block.
  double _leavesLevel = 0.0;

  /// [solo] null renders every layer; a set renders only those layers.
  /// [cricket] / [katydid] null sound every slot of that layer; an index
  /// sounds only that slot. Every timeline and draw runs whatever the solo,
  /// the slot and Insects are, so solos and slots sum to the full render.
  ForestSoundscape({Set<ForestLayer>? solo, int? cricket, int? katydid})
    : _airOn = solo == null || solo.contains(ForestLayer.air),
      _leavesOn = solo == null || solo.contains(ForestLayer.leaves),
      _rustleOn = solo == null || solo.contains(ForestLayer.rustle),
      _cricketsOn = solo == null || solo.contains(ForestLayer.crickets),
      _katydidsOn = solo == null || solo.contains(ForestLayer.katydids),
      _cricket = cricket ?? -1,
      _katydid = katydid ?? -1;

  @override
  String get id => 'forest';

  @override
  List<ParamSpec> get params => _params.specs;

  /// The fixed individuals drawn by [prepare].
  ForestIndividuals get individuals => _individuals;

  /// The chorus timing built by [prepare].
  ForestChorus get chorus => _chorus;

  /// Rustle grains stolen from the voice pool since construction.
  int get stolenVoices => _pool.stolenCount;

  @override
  int get activeVoices {
    var n = _pool.activeCount;
    for (var k = 0; k < _crickets; k++) {
      if (_cricketVoices[k].isActive) n++;
    }
    for (var j = 0; j < _katydids; j++) {
      if (_katydidVoices[j].isActive) n++;
    }
    return n;
  }

  /// True when both bed filter states are exactly 0.0 and no voice is
  /// active. Diagnostics only, never called from render.
  bool get isQuiet => _airLp.isQuiet && _leavesBp.isQuiet && activeVoices == 0;

  @override
  void prepare(int sampleRate, int seed, NoiseBank noise) {
    _params.prepare(sampleRate);
    _noise = noise;
    final white = noise.white;

    _individuals = ForestIndividuals(seed);
    _chorus = ForestChorus(seed, _individuals)..prepare(sampleRate);

    _airPos = Rng(Rng.mix(seed, 3)).nextU32() % noise.pink.length;
    final leavesRng = Rng(Rng.mix(seed, 4));
    _leavesPos = leavesRng.nextU32() % white.length;
    _walk = Modulator(
      leavesRng,
      minHz: ForestRecipe.leavesWalkMinHz,
      maxHz: ForestRecipe.leavesWalkMaxHz,
    )..prepare(sampleRate);
    _rustleCloud = GrainCloud(Rng(Rng.mix(seed, 5)))..prepare(sampleRate);
    _rustleRng = Rng(Rng.mix(seed, 6));

    final wobbles = <Modulator>[];
    for (var k = 0; k < _crickets; k++) {
      final rng = Rng(Rng.mix(seed, 140 + k));
      _cricketVoices[k].prepare(
        sampleRate,
        _individuals.crickets[k],
        white,
        rng.nextU32() % white.length,
      );
      wobbles.add(
        Modulator(
          rng,
          minHz: ForestRecipe.cricketWobbleMinHz,
          maxHz: ForestRecipe.cricketWobbleMaxHz,
        )..prepare(sampleRate),
      );
    }
    _wobbles = List<Modulator>.unmodifiable(wobbles);
    for (var j = 0; j < _katydids; j++) {
      _katydidVoices[j].prepare(
        sampleRate,
        _individuals.katydids[j],
        white,
        Rng(Rng.mix(seed, 240 + j)).nextU32() % white.length,
      );
    }

    _airLp
      ..prepare(sampleRate)
      ..set(BiquadType.lowPass, ForestRecipe.airLowPassHz, ForestRecipe.airQ);
    _leavesBp.prepare(sampleRate);
    _pool.prepare(sampleRate);
    _leavesLevel = 0.0;
  }

  @override
  void setParam(String id, double value) => _params.set(id, value);

  @override
  void render(Float32List left, Float32List right, int frames) {
    _params.advance();
    final insects = _params.value(_insectsIndex);
    final warmth = _params.value(_warmthIndex);
    final wind = _params.value(_windIndex);

    final busL = _busL;
    final busR = _busR;
    clearBlock(busL, frames);
    clearBlock(busR, frames);

    if (_airOn) _renderAir(frames);

    _walk.rateScale = ForestRecipe.walkRateScale(wind);
    final walk = _walk.next();
    _renderLeaves(frames, wind, walk);
    _spawnRustle(frames, ForestRecipe.gust(wind, walk));
    _pool.render(busL, busR, frames);

    _chorus.advance(frames, ForestRecipe.chirpRateScale(warmth));
    _renderCrickets(frames, ForestRecipe.cricketCount(insects));
    _renderKatydids(frames, ForestRecipe.katydidCount(insects));

    const trim = ForestRecipe.outputTrim;
    for (var i = 0; i < frames; i++) {
      left[i] += busL[i] * trim;
      right[i] += busR[i] * trim;
    }
  }

  /// Adds low-passed stereo pink noise at the air gain into the bus.
  void _renderAir(int frames) {
    final tempL = _tempL;
    final tempR = _tempR;
    _airPos = _noise.pink.read(
      tempL,
      tempR,
      _airPos,
      frames,
      ForestRecipe.airGain,
    );
    _airLp.processStereo(tempL, tempR, frames);
    for (var i = 0; i < frames; i++) {
      _busL[i] += tempL[i];
      _busR[i] += tempR[i];
    }
  }

  /// Adds the leaves band at the walk's place and level, ramped per sample
  /// from the previous block's level; skipped when both ends are 0.
  void _renderLeaves(int frames, double wind, double walk) {
    final level = _leavesOn
        ? ForestRecipe.leavesLevel(wind) *
              (1 + ForestRecipe.leavesWalkDepth * walk)
        : 0.0;
    final from = _leavesLevel;
    _leavesLevel = level;
    if (level == 0.0 && from == 0.0) return;
    final tempL = _tempL;
    final tempR = _tempR;
    _leavesBp.set(
      BiquadType.bandPass,
      ForestRecipe.leavesHz(walk),
      ForestRecipe.leavesQ,
    );
    _leavesPos = _noise.white.read(tempL, tempR, _leavesPos, frames, 1.0);
    _leavesBp.processStereo(tempL, tempR, frames);
    addRamp(tempL, _busL, frames, from, level);
    addRamp(tempR, _busR, frames, from, level);
  }

  /// Schedules this block's rustle grains at the gust's rate. Every grain
  /// draws all its values whether or not it sounds.
  void _spawnRustle(int frames, double gust) {
    final rng = _rustleRng;
    final white = _noise.white;
    final cloud = _rustleCloud..rate = ForestRecipe.rustleRate(gust);
    for (
      var offset = cloud.nextStart(frames);
      offset >= 0;
      offset = cloud.nextStart(frames)
    ) {
      final r = rng.nextDouble();
      final q = rng.range(ForestRecipe.rustleMinQ, ForestRecipe.rustleMaxQ);
      final length = rng.range(
        ForestRecipe.rustleMinSeconds,
        ForestRecipe.rustleMaxSeconds,
      );
      final level = rng.range(
        ForestRecipe.rustleMinLevel,
        ForestRecipe.rustleMaxLevel,
      );
      final pan = rng.range(-ForestRecipe.rustlePan, ForestRecipe.rustlePan);
      final position = rng.nextU32() % white.length;
      if (!_rustleOn) continue;
      final cap = length / 3;
      const attackMax = ForestRecipe.rustleAttackSeconds;
      final attack = attackMax < cap ? attackMax : cap;
      _pool.spawn(
        white,
        0,
        position,
        BiquadType.bandPass,
        ForestRecipe.rustleLowHz *
            powD(ForestRecipe.rustleHighHz / ForestRecipe.rustleLowHz, r),
        q,
        attack,
        length - attack,
        level * ForestRecipe.rustleGain,
        pan,
        offset,
      );
    }
  }

  /// Starts and renders the crickets in slot order; a chirp sounds when its
  /// slot is among the first [count] and passes the solo.
  void _renderCrickets(int frames, int count) {
    final chorus = _chorus;
    final crickets = _individuals.crickets;
    for (var k = 0; k < _crickets; k++) {
      final wobble = _wobbles[k].next();
      final voice = _cricketVoices[k];
      final audible = _cricketsOn && (_cricket < 0 || k == _cricket);
      for (
        var offset = chorus.nextChirp(k, frames);
        offset >= 0;
        offset = chorus.nextChirp(k, frames)
      ) {
        if (!audible || k >= count) continue;
        voice.begin(
          offset,
          ForestRecipe.cricketGain * crickets[k].gain,
          1 + ForestRecipe.cricketWobbleDepth * wobble,
        );
      }
      if (chorus.cricketPaused(k)) voice.endAfterPulse();
      voice.render(_busL, _busR, frames, _scratch);
    }
  }

  /// Starts and renders the katydids in slot order; a burst sounds when its
  /// slot is among the first [count] and passes the solo.
  void _renderKatydids(int frames, int count) {
    final chorus = _chorus;
    final katydids = _individuals.katydids;
    for (var j = 0; j < _katydids; j++) {
      final voice = _katydidVoices[j];
      final audible = _katydidsOn && (_katydid < 0 || j == _katydid);
      for (
        var offset = chorus.nextBurst(j, frames);
        offset >= 0;
        offset = chorus.nextBurst(j, frames)
      ) {
        if (!audible || j >= count) continue;
        voice.begin(
          offset,
          ForestRecipe.katydidGain * katydids[j].gain,
          chorus.burstSeconds(j),
        );
      }
      if (chorus.katydidPaused(j)) voice.endAfterPulse();
      voice.render(_busL, _busR, frames, _scratch);
    }
  }

  @override
  void reset() {
    _airLp.reset();
    _leavesBp.reset();
    _pool.reset();
    for (final v in _cricketVoices) {
      v.reset();
    }
    for (final v in _katydidVoices) {
      v.reset();
    }
  }
}
