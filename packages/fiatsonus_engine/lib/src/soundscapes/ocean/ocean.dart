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
import '../common/flutter_band.dart';
import 'ocean_recipe.dart';
import 'ocean_wave.dart';
import 'wave_sets.dart';

/// The six sound layers of the ocean.
enum OceanLayer { swell, waves, foam, pebble, wind, farSurf }

/// Overlapping wave events in sets, plunging or spilling, over a low swell
/// bed and an always-on far surf band, behind one distance low-pass and one
/// reverb. Every recipe number lives in [OceanRecipe].
final class Ocean implements Soundscape {
  final bool _swellOn;
  final bool _wavesOn;
  final bool _foamOn;
  final bool _pebbleOn;
  final bool _windOn;
  final bool _farSurfOn;

  final ParamSet _params = ParamSet(OceanRecipe.params);
  final List<int> _blocks = List<int>.filled(OceanLayer.values.length, 0);

  late NoiseBank _noise;
  int _swellPos = 0;
  int _windPos = 0;

  EventScheduler _scheduler = EventScheduler(
    Rng(0),
    minSeconds: OceanRecipe.firstGapMinSeconds,
    maxSeconds: OceanRecipe.firstGapMaxSeconds,
  );
  WaveSets _sets = WaveSets(Rng(0));
  Rng _waveRng = Rng(0);
  Rng _foamRng = Rng(0);
  Rng _pebbleRng = Rng(0);
  GrainCloud _foamCloud = GrainCloud(Rng(0));
  GrainCloud _pebbleCloud = GrainCloud(Rng(0));
  Modulator _windWalk = Modulator(Rng(0), minHz: 1, maxHz: 1);
  Rng _typeRng = Rng(0);
  final FlutterBand _farSurf = FlutterBand(
    slowMinHz: OceanRecipe.farSurfSlowMinHz,
    slowMaxHz: OceanRecipe.farSurfSlowMaxHz,
    fastMinHz: OceanRecipe.farSurfFastMinHz,
    fastMaxHz: OceanRecipe.farSurfFastMaxHz,
  );

  // Roughness walks of the pink and white amounts, one pair per wave slot.
  List<Modulator> _pinkWalks = const [];
  List<Modulator> _whiteWalks = const [];

  final List<OceanWave> _waves = List<OceanWave>.generate(
    OceanRecipe.maxWaves,
    (_) => OceanWave(),
    growable: false,
  );
  final VoicePool _pool = VoicePool(
    capacity: kMaxVoices - OceanRecipe.maxWaves,
  );
  final Reverb _reverb = Reverb();

  final Biquad _swellLp = Biquad();
  final Biquad _distanceLp = Biquad();
  final Biquad _windBp = Biquad();

  final Float32List _tempL = Float32List(kBlockFrames);
  final Float32List _tempR = Float32List(kBlockFrames);
  final Float32List _busL = Float32List(kBlockFrames);
  final Float32List _busR = Float32List(kBlockFrames);
  final Float32List _grainL = Float32List(kBlockFrames);
  final Float32List _grainR = Float32List(kBlockFrames);
  final Float32List _wetL = Float32List(kBlockFrames);
  final Float32List _wetR = Float32List(kBlockFrames);

  int _wavesStarted = 0;
  int _spillsStarted = 0;
  double _washDrive = 0.0;
  double _pebbleDrive = 0.0;

  bool _first = true;
  double _s = 0.0;
  double _r = 0.0;
  double _d = 0.0;

  // Size-derived values.
  double _sizeScale = 0.0;
  double _thumpChance = 0.0;

  // Rhythm-derived value.
  double _gapScale = 1.0;

  // Distance-derived values.
  double _send = 0.0;
  double _outputGain = 0.0;
  double _grainGain = 0.0;

  // Values reached at the end of the previous block.
  double _prevSend = 0.0;
  double _prevOutputGain = 0.0;
  double _prevGrainGain = 0.0;
  double _windGain = 0.0;

  /// [solo] null renders every layer; a set renders only those layers. Wave
  /// timing, ages, drives and every walk advance whatever the solo.
  Ocean({Set<OceanLayer>? solo})
    : _swellOn = solo == null || solo.contains(OceanLayer.swell),
      _wavesOn = solo == null || solo.contains(OceanLayer.waves),
      _foamOn = solo == null || solo.contains(OceanLayer.foam),
      _pebbleOn = solo == null || solo.contains(OceanLayer.pebble),
      _windOn = solo == null || solo.contains(OceanLayer.wind),
      _farSurfOn = solo == null || solo.contains(OceanLayer.farSurf);

  @override
  String get id => 'ocean';

  @override
  List<ParamSpec> get params => _params.specs;

  /// Waves started since [prepare].
  int get wavesStarted => _wavesStarted;

  /// Spilling waves started since [prepare].
  int get spillsStarted => _spillsStarted;

  /// Wave slots in use.
  int get activeWaves {
    var n = 0;
    for (var i = 0; i < _waves.length; i++) {
      if (_waves[i].isActive) n++;
    }
    return n;
  }

  /// Foam drive `D = min(Σ wave foam drive, 1)` of the last rendered block.
  double get washDrive => _washDrive;

  /// Pebble drive `min(Σ wave pebble drive, 1)` of the last rendered block.
  double get pebbleDrive => _pebbleDrive;

  /// Grains stolen from the voice pool since [prepare].
  int get stolenVoices => _pool.stolenCount;

  /// Blocks in which [layer] was processed.
  int blocksRendered(OceanLayer layer) => _blocks[layer.index];

  @override
  int get activeVoices => activeWaves + _pool.activeCount;

  /// True when every filter state and the reverb memory are exactly 0.0, no
  /// voice is active and no wave is. Scans the reverb memory: diagnostics
  /// only, never called from render.
  bool get isQuiet {
    for (var i = 0; i < _waves.length; i++) {
      final w = _waves[i];
      if (w.isActive || !w.isQuiet) return false;
    }
    return _swellLp.isQuiet &&
        _distanceLp.isQuiet &&
        _windBp.isQuiet &&
        _farSurf.isQuiet &&
        _reverb.isQuiet &&
        _pool.activeCount == 0;
  }

  @override
  void prepare(int sampleRate, int seed, NoiseBank noise) {
    _params.prepare(sampleRate);
    _noise = noise;

    _scheduler = EventScheduler(
      Rng(Rng.mix(seed, 1)),
      minSeconds: OceanRecipe.firstGapMinSeconds,
      maxSeconds: OceanRecipe.firstGapMaxSeconds,
    )..prepare(sampleRate);
    _sets = WaveSets(Rng(Rng.mix(seed, 2)))..prepare();
    _waveRng = Rng(Rng.mix(seed, 3));
    _foamRng = Rng(Rng.mix(seed, 4));
    _pebbleRng = Rng(Rng.mix(seed, 5));
    _foamCloud = GrainCloud(_foamRng)..prepare(sampleRate);
    _pebbleCloud = GrainCloud(_pebbleRng)..prepare(sampleRate);
    final swellRng = Rng(Rng.mix(seed, 6));
    _swellPos = swellRng.nextU32() % noise.brown.length;
    final windRng = Rng(Rng.mix(seed, 7));
    _windPos = windRng.nextU32() % noise.white.length;
    _windWalk = Modulator(
      windRng,
      minHz: OceanRecipe.windWalkMinHz,
      maxHz: OceanRecipe.windWalkMaxHz,
    )..prepare(sampleRate);
    _typeRng = Rng(Rng.mix(seed, 8));
    _farSurf.prepare(sampleRate, Rng(Rng.mix(seed, 9)), noise.pink);
    _farSurf.setBand(OceanRecipe.farSurfHz, OceanRecipe.farSurfQ);
    Modulator walk(int salt) => Modulator(
      Rng(Rng.mix(seed, salt)),
      minHz: OceanRecipe.roughMinHz,
      maxHz: OceanRecipe.roughMaxHz,
    )..prepare(sampleRate);
    _pinkWalks = List<Modulator>.generate(
      OceanRecipe.maxWaves,
      (i) => walk(10 + 2 * i),
      growable: false,
    );
    _whiteWalks = List<Modulator>.generate(
      OceanRecipe.maxWaves,
      (i) => walk(11 + 2 * i),
      growable: false,
    );

    _swellLp.prepare(sampleRate);
    _distanceLp.prepare(sampleRate);
    _windBp.prepare(sampleRate);
    _swellLp.set(
      BiquadType.lowPass,
      OceanRecipe.swellLowPassHz,
      OceanRecipe.lowPassQ,
    );
    _reverb.prepare(sampleRate);
    _pool.prepare(sampleRate);
    for (var i = 0; i < _waves.length; i++) {
      _waves[i].prepare(sampleRate);
    }
    _wavesStarted = 0;
    _spillsStarted = 0;
    _washDrive = 0.0;
    _pebbleDrive = 0.0;
    _windGain = 0.0;
    _first = true;
  }

  @override
  void setParam(String id, double value) => _params.set(id, value);

  @override
  void render(Float32List left, Float32List right, int frames) {
    _params.advance();
    final s = _params.value(OceanRecipe.sizeIndex);
    final r = _params.value(OceanRecipe.rhythmIndex);
    final d = _params.value(OceanRecipe.distanceIndex);
    final beach = _params.value(OceanRecipe.beachIndex);
    final wind = _params.value(OceanRecipe.windIndex);
    final first = _first;

    if (first || s != _s) {
      _s = s;
      _sizeScale = OceanRecipe.sizeScale(s);
      _thumpChance = OceanRecipe.thumpChance(s);
    }
    if (first || r != _r) {
      _r = r;
      _gapScale = OceanRecipe.gapScale(r);
    }
    if (first || d != _d) {
      _d = d;
      _send = OceanRecipe.reverbSend(d);
      _outputGain = OceanRecipe.outputGain(d);
      _grainGain = OceanRecipe.grainDistanceGain(d);
      _distanceLp.set(
        BiquadType.lowPass,
        OceanRecipe.distanceLowPassHz(d),
        OceanRecipe.lowPassQ,
      );
    }

    final windLevel = _windOn ? OceanRecipe.windLevel(wind) : 0.0;
    final windActive = !(windLevel == 0.0 && _windGain == 0.0);
    var windGain = 0.0;
    var walk = 0.0;
    if (windActive) {
      walk = _windWalk.next();
      windGain = _windWalk.modulate(windLevel, OceanRecipe.windWalkDepth);
    }

    if (first) {
      _prevSend = _send;
      _prevOutputGain = _outputGain;
      _prevGrainGain = _grainGain;
      _windGain = windGain;
      _first = false;
    }

    final busL = _busL;
    final busR = _busR;
    clearBlock(busL, frames);
    clearBlock(busR, frames);

    if (_swellOn) {
      final tempL = _tempL;
      final tempR = _tempR;
      _swellPos = _noise.brown.read(
        tempL,
        tempR,
        _swellPos,
        frames,
        OceanRecipe.swellGain,
      );
      _swellLp.processStereo(tempL, tempR, frames);
      for (var i = 0; i < frames; i++) {
        busL[i] += tempL[i];
        busR[i] += tempR[i];
      }
      _blocks[OceanLayer.swell.index]++;
    }

    _farSurf.render(
      _tempL,
      _tempR,
      busL,
      busR,
      frames,
      _farSurfOn ? OceanRecipe.farSurfGain : 0.0,
      OceanRecipe.farSurfSlowDepth,
      OceanRecipe.farSurfFastDepth,
    );
    if (_farSurfOn && OceanRecipe.farSurfGain > 0.0) {
      _blocks[OceanLayer.farSurf.index]++;
    }

    _scheduler.scale = _gapScale;
    for (
      var offset = _scheduler.nextStart(frames);
      offset >= 0;
      offset = _scheduler.nextStart(frames)
    ) {
      final kind = _sets.next();
      _spawn(kind, offset);
      final f = OceanRecipe.gapFactor(kind);
      _scheduler.setGap(
        OceanRecipe.gapMinSeconds * f,
        OceanRecipe.gapMaxSeconds * f,
      );
    }

    for (var i = 0; i < _waves.length; i++) {
      _pinkWalks[i].next();
      _whiteWalks[i].next();
    }

    var rendered = false;
    var drive = 0.0;
    var pebble = 0.0;
    for (var i = 0; i < _waves.length; i++) {
      final w = _waves[i];
      if (!w.isActive) continue;
      w.render(
        _noise,
        busL,
        busR,
        frames,
        audible: _wavesOn,
        pinkWalk: _pinkWalks[i].value,
        whiteWalk: _whiteWalks[i].value,
      );
      rendered = true;
      drive += w.foamDrive;
      pebble += w.pebbleDrive;
    }
    if (rendered && _wavesOn) _blocks[OceanLayer.waves.index]++;
    final drive01 = drive < 1.0 ? drive : 1.0;
    _washDrive = drive01;
    final pebble01 = pebble < 1.0 ? pebble : 1.0;
    _pebbleDrive = pebble01;

    if (_foamOn || _pebbleOn) {
      if (_foamOn) {
        _foamCloud.rate = OceanRecipe.foamMaxRate * drive01;
        if (_foamCloud.rate > 0.0) _blocks[OceanLayer.foam.index]++;
        _spawnFoam(frames, drive01);
      }
      if (_pebbleOn) {
        _pebbleCloud.rate = OceanRecipe.pebbleRate(beach) * pebble01;
        if (_pebbleCloud.rate > 0.0) _blocks[OceanLayer.pebble.index]++;
        _spawnPebbles(frames, OceanRecipe.pebbleLevel(beach) * pebble01);
      }
      final grainL = _grainL;
      final grainR = _grainR;
      clearBlock(grainL, frames);
      clearBlock(grainR, frames);
      _pool.render(grainL, grainR, frames);
      addRamp(grainL, busL, frames, _prevGrainGain, _grainGain);
      addRamp(grainR, busR, frames, _prevGrainGain, _grainGain);
    }

    if (windActive) {
      final tempL = _tempL;
      final tempR = _tempR;
      _windBp.set(
        BiquadType.bandPass,
        OceanRecipe.windBandHz(walk),
        OceanRecipe.windQ,
      );
      _windPos = _noise.white.read(tempL, tempR, _windPos, frames, 1.0);
      _windBp.processStereo(tempL, tempR, frames);
      addRamp(tempL, busL, frames, _windGain, windGain);
      addRamp(tempR, busR, frames, _windGain, windGain);
      _blocks[OceanLayer.wind.index]++;
    }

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
      OceanRecipe.wetGain,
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
    _prevGrainGain = _grainGain;
    _windGain = windGain;
  }

  /// Schedules this block's foam bubble grains; [drive] is the wash drive
  /// `D`.
  void _spawnFoam(int frames, double drive) {
    final rng = _foamRng;
    final cloud = _foamCloud;
    for (
      var offset = cloud.nextStart(frames);
      offset >= 0;
      offset = cloud.nextStart(frames)
    ) {
      final r = rng.nextDouble();
      final level = rng.range(
        OceanRecipe.foamMinLevel,
        OceanRecipe.foamMaxLevel,
      );
      final pan = rng.range(-OceanRecipe.grainPan, OceanRecipe.grainPan);
      final f0 =
          OceanRecipe.bubbleMinHz *
          powD(OceanRecipe.bubbleMaxHz / OceanRecipe.bubbleMinHz, r);
      final damping = OceanRecipe.bubbleDamping(f0);
      _pool.spawnTone(
        f0,
        OceanRecipe.bubbleRise * damping * f0,
        OceanRecipe.bubbleAttackSeconds,
        OceanRecipe.bubbleSeconds(f0) - OceanRecipe.bubbleAttackSeconds,
        OceanRecipe.foamGain * level * drive,
        pan,
        offset,
      );
    }
  }

  /// Schedules this block's pebble grains at peak level [scale]
  /// (`pebbleLevel(beach) × pebble drive`).
  void _spawnPebbles(int frames, double scale) {
    final rng = _pebbleRng;
    final white = _noise.white;
    final cloud = _pebbleCloud;
    for (
      var offset = cloud.nextStart(frames);
      offset >= 0;
      offset = cloud.nextStart(frames)
    ) {
      final r = rng.nextDouble();
      final q = rng.range(OceanRecipe.pebbleMinQ, OceanRecipe.pebbleMaxQ);
      final length = rng.range(
        OceanRecipe.pebbleMinSeconds,
        OceanRecipe.pebbleMaxSeconds,
      );
      final level = rng.range(
        OceanRecipe.pebbleMinLevel,
        OceanRecipe.pebbleMaxLevel,
      );
      final pan = rng.range(-OceanRecipe.grainPan, OceanRecipe.grainPan);
      final channel = rng.nextU32() & 1;
      final position = rng.nextU32() % white.length;
      final cap = length * OceanRecipe.grainAttackMaxShare;
      const attackMax = OceanRecipe.pebbleAttack;
      final attack = attackMax < cap ? attackMax : cap;
      _pool.spawn(
        white,
        channel,
        position,
        BiquadType.bandPass,
        OceanRecipe.pebbleBaseHz * powD(OceanRecipe.pebbleSpanFactor, r),
        q,
        attack,
        length - attack,
        level * scale,
        pan,
        offset,
      );
    }
  }

  /// Draws one wave's values in a fixed order and starts it in the first
  /// free slot. Every value is drawn even when no slot is free, so the
  /// sequence never depends on the slots.
  void _spawn(WaveKind kind, int offset) {
    final typeR = _typeRng.nextDouble();
    final spilling = typeR < OceanRecipe.spillShare;
    final rng = _waveRng;
    final noise = _noise;
    final draw = rng.range(
      OceanRecipe.sizeMin(kind),
      OceanRecipe.sizeMax(kind),
    );
    final build = rng.range(
      OceanRecipe.buildMinSeconds,
      OceanRecipe.buildMaxSeconds,
    );
    final brk = rng.range(
      OceanRecipe.breakMinSeconds,
      OceanRecipe.breakMaxSeconds,
    );
    final wash = rng.range(
      OceanRecipe.washMinSeconds,
      OceanRecipe.washMaxSeconds,
    );
    final pan = rng.range(-OceanRecipe.panCentre, OceanRecipe.panCentre);
    final breakR = rng.nextDouble();
    final washEndHz = rng.range(
      OceanRecipe.washEndMinHz,
      OceanRecipe.washEndMaxHz,
    );
    final pinkPos = rng.nextU32() % noise.pink.length;
    final whitePos = rng.nextU32() % noise.white.length;
    final thumpRoll = rng.nextDouble();
    final thumpDecay = rng.range(
      OceanRecipe.thumpDecayMinSeconds,
      OceanRecipe.thumpDecayMaxSeconds,
    );
    final brownChannel = rng.nextU32() & 1;
    final brownPos = rng.nextU32() % noise.brown.length;

    for (var i = 0; i < _waves.length; i++) {
      final w = _waves[i];
      if (w.isActive) continue;
      w.begin(
        offset: offset,
        size: draw * _sizeScale,
        buildSeconds: build,
        breakSeconds: brk,
        washSeconds: wash,
        pan: pan,
        breakHz:
            OceanRecipe.breakBaseHz * powD(OceanRecipe.breakSpanFactor, breakR),
        washEndHz: washEndHz,
        pinkPos: pinkPos,
        whitePos: whitePos,
        thump: draw >= OceanRecipe.thumpMinDraw && thumpRoll < _thumpChance,
        thumpDecaySeconds: thumpDecay,
        brownChannel: brownChannel,
        brownPos: brownPos,
        spilling: spilling,
      );
      _wavesStarted++;
      if (spilling) _spillsStarted++;
      return;
    }
  }

  @override
  void reset() {
    _swellLp.reset();
    _distanceLp.reset();
    _windBp.reset();
    _farSurf.reset();
    _reverb.reset();
    _pool.reset();
    for (var i = 0; i < _waves.length; i++) {
      _waves[i].reset();
    }
  }
}
