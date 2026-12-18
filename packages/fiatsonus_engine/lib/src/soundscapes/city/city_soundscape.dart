import 'dart:typed_data';

import '../../core/engine_constants.dart';
import '../../core/param_set.dart';
import '../../core/param_spec.dart';
import '../../core/soundscape.dart';
import '../../primitives/biquad.dart';
import '../../primitives/block_ops.dart';
import '../../primitives/dsp_math.dart';
import '../../primitives/event_scheduler.dart';
import '../../primitives/modulator.dart';
import '../../primitives/noise_table.dart';
import '../../primitives/reverb.dart';
import '../../primitives/rng.dart';
import '../../primitives/voice_pool.dart';
import 'city_recipe.dart';
import 'city_roads.dart';
import 'city_vehicle.dart';

/// The sound layers of the city.
enum CityLayer { rumble, hum, tires, engines, hiss }

/// A city at night heard from a window: a low rumble and a slowly swelling
/// hum under cars, motorbikes and buses passing on two or three fixed roads,
/// some buses with an air-brake hiss, behind one distance low-pass and one
/// reverb. Every recipe number lives in [CityRecipe].
final class CitySoundscape implements Soundscape {
  static const int _trafficIndex = 0;
  static const int _distanceIndex = 1;
  static const int _timeIndex = 2;
  static const int _slots = CityRecipe.vehicleSlots;

  final bool _rumbleOn;
  final bool _humOn;
  final bool _tiresOn;
  final bool _enginesOn;
  final bool _hissOn;

  /// The only road whose pass-bys sound; -1 = every road.
  final int _road;

  final ParamSet _params = ParamSet(CityRecipe.params);

  late NoiseBank _noise;
  late CityRoads _roads;
  int _rate = 48000;

  int _rumblePos = 0;
  int _humPos = 0;
  Modulator _rumbleWalk = Modulator(Rng(0), minHz: 1, maxHz: 1);
  Modulator _humWalk = Modulator(Rng(0), minHz: 1, maxHz: 1);
  EventScheduler _timer = EventScheduler(Rng(0), minSeconds: 1, maxSeconds: 1);
  Rng _values = Rng(0);
  Rng _bagRng = Rng(0);
  Uint8List _bag = Uint8List(0);
  int _bagLeft = 0;

  final List<CityVehicle> _vehicles = List<CityVehicle>.generate(
    _slots,
    (_) => CityVehicle(),
    growable: false,
  );

  /// Wobble walk of oscillator `k` of slot `s` at `3·s + k`.
  List<Modulator> _wobbles = const [];

  // Per-slot hiss, armed by a bus at its start; countdown -1 = none.
  final Uint8List _slotAudible = Uint8List(_slots);
  final Int32List _hissCountdown = Int32List(_slots);
  final Float64List _hissSeconds = Float64List(_slots);
  final Float64List _hissLevel = Float64List(_slots);
  final Int32List _hissPos = Int32List(_slots);
  final Float64List _hissPan = Float64List(_slots);

  final VoicePool _pool = VoicePool(capacity: CityRecipe.hissVoices);
  final Reverb _reverb = Reverb();
  final Biquad _rumbleLp = Biquad();
  final Biquad _humBp = Biquad();
  final Biquad _distanceLp = Biquad();

  final Float32List _tempL = Float32List(kBlockFrames);
  final Float32List _tempR = Float32List(kBlockFrames);
  final Float32List _mixL = Float32List(kBlockFrames);
  final Float32List _mixR = Float32List(kBlockFrames);
  final Float32List _wetL = Float32List(kBlockFrames);
  final Float32List _wetR = Float32List(kBlockFrames);

  final Int32List _startedOf = Int32List(CityVehicleType.values.length);
  int _started = 0;
  int _dropped = 0;

  bool _first = true;
  double _d = 0.0;
  double _send = 0.0;

  // Values reached at the end of the previous block.
  double _prevSend = 0.0;
  double _rumbleLevel = 0.0;
  double _humLevel = 0.0;

  /// [solo] null renders every layer; a set renders only those layers.
  /// [road] null sounds the pass-bys of every road; an index sounds only
  /// that road's (rumble and hum are not affected). Every walk, the timer,
  /// every draw and every slot run whatever the solo and the road are, so
  /// solos and roads sum to the full render.
  CitySoundscape({Set<CityLayer>? solo, int? road})
    : _rumbleOn = solo == null || solo.contains(CityLayer.rumble),
      _humOn = solo == null || solo.contains(CityLayer.hum),
      _tiresOn = solo == null || solo.contains(CityLayer.tires),
      _enginesOn = solo == null || solo.contains(CityLayer.engines),
      _hissOn = solo == null || solo.contains(CityLayer.hiss),
      _road = road ?? -1;

  @override
  String get id => 'city';

  @override
  List<ParamSpec> get params => _params.specs;

  /// The fixed roads drawn by [prepare].
  CityRoads get roads => _roads;

  /// Pass-bys that got a slot since [prepare].
  int get vehiclesStarted => _started;

  /// Pass-bys of [type] that got a slot since [prepare].
  int vehiclesStartedOf(CityVehicleType type) => _startedOf[type.index];

  /// Pass-bys that found no free slot since [prepare].
  int get vehiclesDropped => _dropped;

  /// Vehicle slots in use.
  int get activeVehicles {
    var n = 0;
    for (var i = 0; i < _slots; i++) {
      if (_vehicles[i].isActive) n++;
    }
    return n;
  }

  /// Hiss voices stolen from the pool since construction.
  int get stolenVoices => _pool.stolenCount;

  @override
  int get activeVoices => activeVehicles + _pool.activeCount;

  /// True when every filter state and the reverb memory are exactly 0.0, no
  /// hiss voice is active and no vehicle is. Scans the reverb memory:
  /// diagnostics only, never called from render.
  bool get isQuiet {
    for (var i = 0; i < _slots; i++) {
      final v = _vehicles[i];
      if (v.isActive || !v.isQuiet) return false;
    }
    return _rumbleLp.isQuiet &&
        _humBp.isQuiet &&
        _distanceLp.isQuiet &&
        _reverb.isQuiet &&
        _pool.activeCount == 0;
  }

  @override
  void prepare(int sampleRate, int seed, NoiseBank noise) {
    _rate = sampleRate;
    _params.prepare(sampleRate);
    _noise = noise;

    _roads = CityRoads(Rng.mix(seed, 1));

    final rumbleRng = Rng(Rng.mix(seed, 2));
    _rumblePos = rumbleRng.nextU32() % noise.brown.length;
    _rumbleWalk = Modulator(
      rumbleRng,
      minHz: CityRecipe.rumbleWalkMinHz,
      maxHz: CityRecipe.rumbleWalkMaxHz,
    )..prepare(sampleRate);
    final humRng = Rng(Rng.mix(seed, 3));
    _humPos = humRng.nextU32() % noise.pink.length;
    _humWalk = Modulator(
      humRng,
      minHz: CityRecipe.humWalkMinHz,
      maxHz: CityRecipe.humWalkMaxHz,
    )..prepare(sampleRate);

    _timer = EventScheduler(
      Rng(Rng.mix(seed, 4)),
      minSeconds: CityRecipe.eventBaseSeconds * CityRecipe.eventGapMin,
      maxSeconds: CityRecipe.eventBaseSeconds * CityRecipe.eventGapMax,
    )..prepare(sampleRate);
    _values = Rng(Rng.mix(seed, 5));
    _bagRng = Rng(Rng.mix(seed, 6));
    _bag = Uint8List(2 * _roads.count);
    _bagLeft = 0;

    _wobbles = List<Modulator>.generate(
      3 * _slots,
      (i) => Modulator(
        Rng(Rng.mix(seed, 100 + i)),
        minHz: CityRecipe.engineWobbleMinHz,
        maxHz: CityRecipe.engineWobbleMaxHz,
      )..prepare(sampleRate),
      growable: false,
    );
    for (var i = 0; i < _slots; i++) {
      _vehicles[i].prepare(sampleRate);
    }
    _hissCountdown.fillRange(0, _slots, -1);
    _slotAudible.fillRange(0, _slots, 0);

    _rumbleLp.prepare(sampleRate);
    _humBp
      ..prepare(sampleRate)
      ..set(BiquadType.bandPass, CityRecipe.humHz, CityRecipe.humQ);
    _distanceLp.prepare(sampleRate);
    _reverb.prepare(sampleRate);
    _pool.prepare(sampleRate);

    _startedOf.fillRange(0, _startedOf.length, 0);
    _started = 0;
    _dropped = 0;
    _first = true;
  }

  @override
  void setParam(String id, double value) => _params.set(id, value);

  @override
  void render(Float32List left, Float32List right, int frames) {
    _params.advance();
    final traffic = _params.value(_trafficIndex);
    final slider = _params.value(_distanceIndex);
    final time = _params.value(_timeIndex);
    final first = _first;

    final d = CityRecipe.distance(slider);
    if (first || d != _d) {
      _d = d;
      _send = CityRecipe.reverbSend(d);
      _distanceLp.set(
        BiquadType.lowPass,
        CityRecipe.lowPassHz(d),
        CityRecipe.lowPassQ,
      );
    }

    final rumbleWalk = _rumbleWalk.next();
    final rumbleLevel = CityRecipe.rumbleLevel(traffic, time, rumbleWalk);
    final humLevel = CityRecipe.humLevel(_humWalk.next());
    if (first) {
      _prevSend = _send;
      _rumbleLevel = rumbleLevel;
      _humLevel = humLevel;
      _first = false;
    }

    final mixL = _mixL;
    final mixR = _mixR;
    clearBlock(mixL, frames);
    clearBlock(mixR, frames);
    final tempL = _tempL;
    final tempR = _tempR;

    if (_rumbleOn) {
      _rumblePos = _noise.brown.read(tempL, tempR, _rumblePos, frames, 1.0);
      _rumbleLp
        ..set(
          BiquadType.lowPass,
          CityRecipe.rumbleHz(rumbleWalk),
          CityRecipe.rumbleQ,
        )
        ..processStereo(tempL, tempR, frames);
      addRamp(tempL, mixL, frames, _rumbleLevel, rumbleLevel);
      addRamp(tempR, mixR, frames, _rumbleLevel, rumbleLevel);
    }
    _rumbleLevel = rumbleLevel;

    if (_humOn) {
      _humPos = _noise.pink.read(tempL, tempR, _humPos, frames, 1.0);
      _humBp.processStereo(tempL, tempR, frames);
      addRamp(tempL, mixL, frames, _humLevel, humLevel);
      addRamp(tempR, mixR, frames, _humLevel, humLevel);
    }
    _humLevel = humLevel;

    final timer = _timer..scale = CityRecipe.eventScale(traffic, time);
    for (
      var offset = timer.nextStart(frames);
      offset >= 0;
      offset = timer.nextStart(frames)
    ) {
      _spawn(offset, time);
    }

    final noise = _noise;
    final wobbles = _wobbles;
    for (var i = 0; i < _slots; i++) {
      final v = _vehicles[i];
      if (!v.isActive) continue;
      v.render(
        noise,
        mixL,
        mixR,
        frames,
        tires: _tiresOn,
        engines: _enginesOn,
        wobble0: wobbles[3 * i].next(),
        wobble1: wobbles[3 * i + 1].next(),
        wobble2: wobbles[3 * i + 2].next(),
      );
    }

    _spawnHiss(frames);
    // The hiss gain sits on the pool's bus, not in the voice level, which
    // the pool clamps at 4.0. With no active voice nothing is pending (a
    // stolen voice's fade-out belongs to the voice that took its place), so
    // the step is skipped.
    if (_pool.activeCount > 0) {
      clearBlock(tempL, frames);
      clearBlock(tempR, frames);
      _pool.render(tempL, tempR, frames);
      const hiss = CityRecipe.hissGain;
      addRamp(tempL, mixL, frames, hiss, hiss);
      addRamp(tempR, mixR, frames, hiss, hiss);
    }

    _distanceLp.processStereo(mixL, mixR, frames);
    final wetL = _wetL;
    final wetR = _wetR;
    clearBlock(wetL, frames);
    clearBlock(wetR, frames);
    _reverb.process(
      mixL,
      mixR,
      wetL,
      wetR,
      frames,
      _prevSend,
      _send,
      CityRecipe.reverbWet,
    );
    _prevSend = _send;

    const trim = CityRecipe.outputTrim;
    for (var i = 0; i < frames; i++) {
      left[i] += (mixL[i] + wetL[i]) * trim;
      right[i] += (mixR[i] + wetR[i]) * trim;
    }
  }

  /// The next road from the shuffled bag, refilled with every road twice
  /// when empty.
  int _nextRoad() {
    final bag = _bag;
    if (_bagLeft == 0) {
      for (var i = 0; i < bag.length; i++) {
        bag[i] = i >> 1;
      }
      final rng = _bagRng;
      for (var i = bag.length - 1; i > 0; i--) {
        final j = (rng.nextDouble() * (i + 1)).floor();
        final t = bag[i];
        bag[i] = bag[j];
        bag[j] = t;
      }
      _bagLeft = bag.length;
    }
    return bag[--_bagLeft];
  }

  /// Draws one pass-by's values in the fixed order and starts it in the
  /// lowest free slot. Every value is drawn whatever the slots, the solo
  /// and the road are.
  void _spawn(int offset, double time) {
    final rng = _values;
    final noise = _noise;
    final typeRoll = rng.nextDouble();
    final direction = (rng.nextU32() & 1) == 0 ? 1 : -1;
    final secondsR = rng.nextDouble();
    final levelR = rng.nextDouble();
    final tireR = rng.nextDouble();
    final tireQR = rng.nextDouble();
    final engineR = rng.nextDouble();
    final engineLowPassR = rng.nextDouble();
    final dropR = rng.nextDouble();
    final oscillators = 2 + (rng.nextU32() & 1);
    const detune = CityRecipe.engineDetune;
    final detune0 = rng.range(-detune, detune);
    final detune1 = rng.range(-detune, detune);
    final detune2 = rng.range(-detune, detune);
    final pinkPos = rng.nextU32() % noise.pink.length;
    // Unused draw: it was the removed noise engine's brown table position;
    // it stays so every later draw, and so the timeline, does not move.
    rng.nextU32();
    final hissRoll = rng.nextDouble();
    final hissAtR = rng.nextDouble();
    final hissSecondsR = rng.nextDouble();
    final hissPos = rng.nextU32() % noise.white.length;
    final road = _nextRoad();

    var slot = -1;
    for (var i = 0; i < _slots; i++) {
      if (!_vehicles[i].isActive) {
        slot = i;
        break;
      }
    }
    if (slot < 0) {
      _dropped++;
      return;
    }

    final roads = _roads;
    final type = CityRecipe.typeOf(typeRoll, time);
    final t = type.index;
    final metres = roads.metres(road);
    final angle = roads.angle(road);
    final bright = roads.bright(road);
    final seconds = _lerp(
      CityRecipe.passMinSeconds[t],
      CityRecipe.passMaxSeconds[t],
      secondsR,
    );
    final base =
        _lerp(CityRecipe.vehicleMinLevel, CityRecipe.vehicleMaxLevel, levelR) *
        roads.gain(road) *
        roads.norm;
    final audible = _road < 0 || _road == road;
    _vehicles[slot].begin(
      offset: offset,
      seconds: seconds,
      tireLevel: base * CityRecipe.tireGain,
      engineLevel: base * CityRecipe.engineGain * CityRecipe.engineBoost[t],
      metres: metres,
      angle: angle,
      direction: direction,
      drop: _lerp(CityRecipe.dropMin, CityRecipe.dropMax, dropR),
      tireHz:
          CityRecipe.tireLowHz *
          powD(2.0, CityRecipe.tireOctaves * tireR) *
          bright,
      tireQ: _lerp(CityRecipe.tireMinQ, CityRecipe.tireMaxQ, tireQR),
      engineHz: _lerp(
        CityRecipe.engineMinHz[t],
        CityRecipe.engineMaxHz[t],
        engineR,
      ),
      engineLowPassHz:
          _lerp(
            CityRecipe.engineLowPassMinHz,
            CityRecipe.engineLowPassMaxHz,
            engineLowPassR,
          ) *
          bright,
      oscillators: oscillators,
      detune0: detune0,
      detune1: detune1,
      detune2: detune2,
      pinkPos: pinkPos,
      audible: audible,
    );
    _started++;
    _startedOf[t]++;
    _slotAudible[slot] = audible ? 1 : 0;
    _hissCountdown[slot] = -1;

    if (type == CityVehicleType.bus && hissRoll < CityRecipe.hissChance) {
      final n = (seconds * _rate).round();
      final length = n > 2 ? n : 2;
      final hissAt = _lerp(CityRecipe.hissMinAt, CityRecipe.hissMaxAt, hissAtR);
      _hissCountdown[slot] = offset + (hissAt * length).round();
      _hissSeconds[slot] = _lerp(
        CityRecipe.hissMinSeconds,
        CityRecipe.hissMaxSeconds,
        hissSecondsR,
      );
      _hissLevel[slot] = base;
      _hissPos[slot] = hissPos;
      _hissPan[slot] = CityRecipe.panAt(
        2 * hissAt - 1,
        metres,
        angle,
        direction,
      );
    }
  }

  /// Spawns every hiss whose countdown falls inside this block, when the
  /// hiss sounds and its slot is audible; the countdown is consumed either
  /// way.
  void _spawnHiss(int frames) {
    final countdown = _hissCountdown;
    for (var i = 0; i < _slots; i++) {
      final at = countdown[i];
      if (at < 0) continue;
      if (at >= frames) {
        countdown[i] = at - frames;
        continue;
      }
      countdown[i] = -1;
      if (!_hissOn || _slotAudible[i] == 0) continue;
      _pool.spawn(
        _noise.white,
        0,
        _hissPos[i],
        BiquadType.highPass,
        CityRecipe.hissHz,
        CityRecipe.hissQ,
        CityRecipe.hissAttackSeconds,
        _hissSeconds[i],
        _hissLevel[i],
        _hissPan[i],
        at,
      );
    }
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;

  @override
  void reset() {
    _rumbleLp.reset();
    _humBp.reset();
    _distanceLp.reset();
    _reverb.reset();
    _pool.reset();
    for (var i = 0; i < _slots; i++) {
      _vehicles[i].reset();
    }
    _hissCountdown.fillRange(0, _slots, -1);
  }
}
