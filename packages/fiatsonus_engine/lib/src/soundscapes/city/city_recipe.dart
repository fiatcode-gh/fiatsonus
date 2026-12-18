import 'dart:math' as math;

import '../../core/param_spec.dart';
import '../../primitives/dsp_math.dart';

/// The three kinds of vehicle; [index] addresses the three-entry tables of
/// [CityRecipe].
enum CityVehicleType { car, motorbike, bus }

/// Every number of the city recipe and its param mappings. Values marked
/// "tuned" are set by measurement and the listening rounds; the rest are the
/// design doc's recipe. Three-entry tables are indexed by
/// [CityVehicleType.index] (car, motorbike, bus).
abstract final class CityRecipe {
  /// The user controls, in index order.
  static const List<ParamSpec> params = [
    ParamSpec('traffic', 'Traffic', 0.4),
    ParamSpec('distance', 'Distance', 0.6),
    ParamSpec('time', 'Time of night', 0.5),
  ];

  /// Gain on the whole mix (tuned).
  static const double outputTrim = 1.84;

  // Rumble: low-passed brown noise whose cutoff a slow walk moves.

  /// Rumble level at defaults with the walk at 0 (tuned).
  static const double rumbleGain = 0.0714;

  /// Low-pass cutoff at walk −1 and +1, in Hz, and the filter's Q.
  static const double rumbleLowHz = 80;
  static const double rumbleHighHz = 250;
  static const double rumbleQ = 0.7071;

  /// How far the walk moves the rumble level (`1 + depth × walk`), and the
  /// walk's rate range in Hz.
  static const double rumbleWalkDepth = 0.25;
  static const double rumbleWalkMinHz = 0.01;
  static const double rumbleWalkMaxHz = 0.05;

  // Hum: the city's band-passed glow, swelling and fading on a slow walk.

  /// Hum level (tuned), band centre in Hz and Q.
  static const double humGain = 0.176;
  static const double humHz = 400;
  static const double humQ = 0.7;

  /// How far the walk moves the hum level (`1 + depth × walk`; picked by
  /// ear), and the walk's rate range in Hz.
  static const double humWalkDepth = 0.3;
  static const double humWalkMinHz = 0.02;
  static const double humWalkMaxHz = 0.1;

  // Events: one timeline of pass-bys for every road and type.

  /// Mean gap in seconds at Traffic 0 and 1, at Time 0.5.
  static const double eventGapAtTraffic0Seconds = 30;
  static const double eventGapAtTraffic1Seconds = 2;

  /// The scheduler's base gap in seconds (√60), and its gap range as shares
  /// of the base.
  static const double eventBaseSeconds = 7.745966692414834;
  static const double eventGapMin = 0.5;
  static const double eventGapMax = 1.5;

  /// Vehicle slots, and voices of the air-brake hiss pool.
  static const int vehicleSlots = 16;
  static const int hissVoices = 4;

  /// Pass-by length range in seconds (car, motorbike, bus).
  static const List<double> passMinSeconds = [3, 2, 6];
  static const List<double> passMaxSeconds = [10, 5, 14];

  /// Engine base frequency range in Hz (car, motorbike, bus).
  static const List<double> engineMinHz = [40, 80, 30];
  static const List<double> engineMaxHz = [120, 200, 60];

  /// Engine level factor (car, motorbike, bus).
  static const List<double> engineBoost = [1.0, 2.0, 1.0];

  /// Vehicle level range before the road gain.
  static const double vehicleMinLevel = 0.7;
  static const double vehicleMaxLevel = 1.0;

  // Tires: band-passed noise, the reference layer.

  /// Tire level (the reference, never tuned); lowest band centre in Hz and
  /// the span of centres in octaves above it (548–1096 Hz).
  static const double tireGain = 1.0;
  static const double tireLowHz = 548;
  static const double tireOctaves = 1.0;

  /// Tire band Q range (picked by ear).
  static const double tireMinQ = 0.46;
  static const double tireMaxQ = 0.70;

  // Engines.

  /// Engine level (tuned).
  static const double engineGain = 0.0883;

  /// Engine low-pass cutoff range in Hz, and its Q.
  static const double engineLowPassMinHz = 400;
  static const double engineLowPassMaxHz = 900;
  static const double engineQ = 0.7071;

  /// Largest detune of each oscillator (± this share of its pitch), and the
  /// wobble's depth and rate range in Hz.
  static const double engineDetune = 0.01;
  static const double engineWobbleDepth = 0.01;
  static const double engineWobbleMinHz = 0.5;
  static const double engineWobbleMaxHz = 4.0;

  /// Pitch fall range over a whole pass-by (share of the pitch).
  static const double dropMin = 0.03;
  static const double dropMax = 0.08;

  // Roads.

  /// Road distance range in metres, and the half length of a road's audible
  /// stretch.
  static const double roadMinMetres = 20;
  static const double roadMaxMetres = 150;
  static const double roadHalfLengthMetres = 120;

  /// Largest road angle off centre, in radians (30°).
  static const double roadMaxAngle = 30 * math.pi / 180;

  /// Gain and brightness at [roadMaxMetres].
  static const double roadFloor = 0.3;
  static const double roadBrightFloor = 0.7;

  /// Pan range (±).
  static const double panWidth = 0.9;

  // Air-brake hiss: a short burst of high-passed white noise on some bus
  // pass-bys.

  /// Chance per bus pass-by, and the range of its place as a share of the
  /// pass.
  static const double hissChance = 0.5;
  static const double hissMinAt = 0.3;
  static const double hissMaxAt = 0.7;

  /// Hiss length range and attack in seconds, high-pass cutoff in Hz and Q.
  static const double hissMinSeconds = 0.5;
  static const double hissMaxSeconds = 1.5;
  static const double hissAttackSeconds = 0.05;
  static const double hissHz = 2000;
  static const double hissQ = 0.7071;

  /// Gain on the hiss pool's bus (tuned): the hiss sits 11 LU under the
  /// tires in its own half-second windows at Traffic 1.
  static const double hissGain = 3.73;

  // Distance: low-pass and reverb send on the whole mix.

  /// Distance `d` at slider 0.
  static const double distanceFloor = 0.3;

  /// Low-pass cutoff at `d` 0 and 1 in Hz, and its Q.
  static const double lowPassNearHz = 3000;
  static const double lowPassFarHz = 800;
  static const double lowPassQ = 0.7071;

  /// Reverb send at `d` 0, its span to `d` 1, and the wet gain.
  static const double reverbSendMin = 0.1;
  static const double reverbSendSpan = 0.5;
  static const double reverbWet = 0.5;

  /// Mean gap between pass-bys in seconds at Time 0.5: 30 s at Traffic 0,
  /// 2 s at Traffic 1.
  static double eventSeconds(double traffic) =>
      eventGapAtTraffic0Seconds *
      powD(eventGapAtTraffic1Seconds / eventGapAtTraffic0Seconds, traffic);

  /// Events per unit time relative to Time 0.5: ×1.5 at Time 0, ×0.5 at 1.
  static double timeRate(double time) => 1.5 - time;

  /// The scheduler's gap scale.
  static double eventScale(double traffic, double time) =>
      eventSeconds(traffic) / eventBaseSeconds / timeRate(time);

  /// Motorbike share of the pass-bys.
  static double bikeShare(double time) => 0.10 + 0.45 * time;

  /// Bus share of the pass-bys; the car has the rest.
  static double busShare(double time) => 0.15 - 0.10 * time;

  /// The vehicle type a uniform [roll] in `[0, 1)` picks at [time].
  static CityVehicleType typeOf(double roll, double time) {
    final bike = bikeShare(time);
    if (roll < bike) return CityVehicleType.motorbike;
    if (roll < bike + busShare(time)) return CityVehicleType.bus;
    return CityVehicleType.car;
  }

  /// Rumble level; [rumbleGain] at defaults with [walk] 0.
  static double rumbleLevel(double traffic, double time, double walk) =>
      rumbleGain *
      (0.5 + 1.25 * traffic) *
      (1.25 - 0.5 * time) *
      (1 + rumbleWalkDepth * walk);

  /// Rumble low-pass cutoff in Hz for [walk] in −1..1.
  static double rumbleHz(double walk) =>
      rumbleLowHz * powD(rumbleHighHz / rumbleLowHz, (1 + walk) / 2);

  /// Hum level for [walk] in −1..1.
  static double humLevel(double walk) => humGain * (1 + humWalkDepth * walk);

  /// Distance `d` in 0.3..1 for the slider in 0..1.
  static double distance(double slider) =>
      distanceFloor + (1 - distanceFloor) * slider;

  /// Mix low-pass cutoff in Hz at distance [d].
  static double lowPassHz(double d) =>
      lowPassNearHz * powD(lowPassFarHz / lowPassNearHz, d);

  /// Reverb send at distance [d].
  static double reverbSend(double d) => reverbSendMin + reverbSendSpan * d;

  /// Position of [metres] on the road range, 0 at 20 m, 1 at 150 m.
  static double _roadX(double metres) =>
      math.log(metres / roadMinMetres) /
      math.log(roadMaxMetres / roadMinMetres);

  /// Road gain: 1 at 20 m, [roadFloor] at 150 m.
  static double roadGain(double metres) => powD(roadFloor, _roadX(metres));

  /// Road brightness: 1 at 20 m, [roadBrightFloor] at 150 m.
  static double roadBright(double metres) =>
      powD(roadBrightFloor, _roadX(metres));

  /// Pass-by envelope over [u] in −1 (start) .. +1 (end): a raised cosine,
  /// exactly 0 at and outside the ends.
  static double bell(double u) =>
      u > -1 && u < 1 ? 0.5 * (1 + math.cos(math.pi * u)) : 0.0;

  /// Normalised approach speed: −1 at the start, 0 at the midpoint, +1 at
  /// the end; steeper at the midpoint for a nearer road.
  static double dopplerShape(double u, double metres) {
    const l = roadHalfLengthMetres;
    final x = u * l;
    return (x / math.sqrt(x * x + metres * metres)) /
        (l / math.sqrt(l * l + metres * metres));
  }

  /// Pitch factor: falls by [drop] from start to end, fastest at the
  /// midpoint.
  static double pitchFactor(double u, double metres, double drop) =>
      1 - drop / 2 * dopplerShape(u, metres);

  /// Pan at [u] for a road at [metres] and [angle] radians, travelled in
  /// [direction] ±1.
  static double panAt(double u, double metres, double angle, int direction) =>
      panWidth *
      math.sin(
        clampD(
          angle + direction * math.atan(u * roadHalfLengthMetres / metres),
          -math.pi / 2,
          math.pi / 2,
        ),
      );
}
