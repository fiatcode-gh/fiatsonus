import 'dart:math' as math;

import '../../core/param_spec.dart';
import '../../primitives/dsp_math.dart';

/// Every number of the stream recipe (PLAN D3, D5, D7, D8) and its param
/// mappings. The design doc's stream tables state the same values; change
/// both together.
abstract final class StreamRecipe {
  /// The user controls, in index order.
  static const List<ParamSpec> params = [
    ParamSpec('flow', 'Flow', 0.5),
    ParamSpec('size', 'Size', 0.4),
    ParamSpec('rockiness', 'Rockiness', 0.4),
    ParamSpec('distance', 'Distance', 0.3),
  ];

  static const int flowIndex = 0;
  static const int sizeIndex = 1;
  static const int rockinessIndex = 2;
  static const int distanceIndex = 3;

  // Tunable constants: set by measurement, then only by the listening loop.
  static const double bubbleGain = 0.4;
  static const double bedGain = 0.226;
  static const double splashGain = 3.77;
  static const double wetGain = 0.5;
  static const double outputTrim = 1.61;

  // Gurgle: bubble grains.

  /// Gurgle bubbles per second: `gurgleMinRate + gurgleRateSpan × f^1.5`.
  static const double gurgleMinRate = 20;
  static const double gurgleRateSpan = 180;

  /// Spot centre: `bubbleMinHz × (bubbleMaxHz / bubbleMinHz)^pitch`.
  static const double bubbleMinHz = 250;
  static const double bubbleMaxHz = 700;

  /// End/start frequency ratio of a bubble, uniform in this range.
  static const double bubbleSweepMin = 1.1;
  static const double bubbleSweepMax = 1.3;

  /// Per-bubble pitch jitter `(1 − s) × ((1 + s) / (1 − s))^r`.
  static const double bubbleSpread = 0.15;
  static const double bubbleAttackSeconds = 0.001;
  static const double bubbleMinLevel = 0.5;
  static const double bubbleMaxLevel = 1.0;

  /// Grain attacks are capped at this share of the grain length.
  static const double grainAttackMaxShare = 1 / 3;

  /// Highest frequency a sine bubble may reach.
  static const double pitchCapHz = 1500;

  // Clusters.
  static const double clusterGapMinSeconds = 0.5;
  static const double clusterGapMaxSeconds = 3;
  static const int clusterMinBubbles = 3;
  static const int clusterMaxBubbles = 12;
  static const double clusterWindowMinSeconds = 0.05;
  static const double clusterWindowMaxSeconds = 0.2;

  // Splashes.

  /// Splash band-pass centre: `splashBaseHz × splashSpanFactor^r`.
  static const double splashBaseHz = 1000;
  static const double splashSpanFactor = 6;
  static const double splashMinQ = 0.7;
  static const double splashMaxQ = 1.5;
  static const double splashMinSeconds = 0.02;
  static const double splashMaxSeconds = 0.08;
  static const double splashMinAttack = 0.0015;
  static const double splashMaxAttack = 0.002;
  static const double splashMinLevel = 0.5;
  static const double splashMaxLevel = 1.0;

  // Bed.
  static const double bedLowPassHz = 4000;

  /// Bed band-pass centre: `bedCentreHz(s) × (1 + bedWalkSpan × walk)`.
  static const double bedWalkSpan = 0.2;
  static const double bedWalkMinHz = 0.05;
  static const double bedWalkMaxHz = 0.2;
  static const double bedGainWalkADepth = 0.10;
  static const double bedGainWalkAMinHz = 0.03;
  static const double bedGainWalkAMaxHz = 0.1;
  static const double bedGainWalkBDepth = 0.06;
  static const double bedGainWalkBMinHz = 0.1;
  static const double bedGainWalkBMaxHz = 0.4;
  static const double lowPassQ = 0.7071;

  static const double _gurgleRateExponent = 1.5;
  static const double _bedLevelBase = 0.5;
  static const double _clusterGapScaleBase = 2;
  static const double _clusterGapScaleRatio = 0.25;
  static const double _sizeShiftBase = 1.4;
  static const double _sizeShiftEnd = 0.6;
  static const double _bubbleMinSecondsBase = 0.010;
  static const double _bubbleMinSecondsSpan = 0.020;
  static const double _bubbleMaxSecondsBase = 0.030;
  static const double _bubbleMaxSecondsSpan = 0.030;
  static const double _bedCentreBaseHz = 2500;
  static const double _bedCentreEndHz = 600;
  static const double _bedQBase = 0.8;
  static const double _bedQSpan = 0.3;
  static const double _splashRateBase = 0.5;
  static const double _splashRateSpan = 2.5;
  static const int _clusterCountSpan = 9;
  static const double _distanceLowPassHz = 12000;
  static const double _distanceLowPassEndHz = 2500;
  static const double _reverbSendBase = 0.1;
  static const double _reverbSendSpan = 0.4;
  static const double _distanceLevelDb = -9.0;
  static const double _spotFullMetres = 3;
  static const double _spotNearMetres = 2;
  static const double _spotFarMetres = 6;

  static double _unit(double x) => clampD(x, 0.0, 1.0);

  /// Gurgle bubbles per second for flow [f].
  static double gurgleRate(double f) =>
      gurgleMinRate + gurgleRateSpan * powD(_unit(f), _gurgleRateExponent);

  /// Bed level for flow [f] (−6 dB at flow 0).
  static double bedLevel(double f) =>
      bedGain * (_bedLevelBase + (1 - _bedLevelBase) * _unit(f));

  /// Factor on the cluster gaps for flow [f].
  static double clusterGapScale(double f) =>
      _clusterGapScaleBase * powD(_clusterGapScaleRatio, _unit(f));

  /// Factor on bubble pitch for size [s].
  static double sizeShift(double s) =>
      _sizeShiftBase * powD(_sizeShiftEnd / _sizeShiftBase, _unit(s));

  /// Shortest bubble for size [s].
  static double bubbleMinSeconds(double s) =>
      _bubbleMinSecondsBase + _bubbleMinSecondsSpan * _unit(s);

  /// Longest bubble for size [s].
  static double bubbleMaxSeconds(double s) =>
      _bubbleMaxSecondsBase + _bubbleMaxSecondsSpan * _unit(s);

  /// Bed band-pass centre before the walk, for size [s].
  static double bedCentreHz(double s) =>
      _bedCentreBaseHz * powD(_bedCentreEndHz / _bedCentreBaseHz, _unit(s));

  /// Bed band-pass Q for size [s].
  static double bedQ(double s) => _bedQBase - _bedQSpan * _unit(s);

  /// Splashes per second for rockiness [k].
  static double splashRate(double k) =>
      _splashRateBase + _splashRateSpan * _unit(k);

  /// Most bubbles in one cluster for rockiness [k].
  static int clusterMaxCount(double k) =>
      clusterMinBubbles + (_clusterCountSpan * _unit(k)).round();

  /// Whole-mix low-pass for distance [d].
  static double distanceLowPassHz(double d) =>
      _distanceLowPassHz *
      powD(_distanceLowPassEndHz / _distanceLowPassHz, _unit(d));

  /// Reverb send for distance [d].
  static double reverbSend(double d) =>
      _reverbSendBase + _reverbSendSpan * _unit(d);

  /// Output gain for distance [d].
  static double outputGain(double d) =>
      outputTrim * dbToGain(_distanceLevelDb * _unit(d));

  /// Bubble centre of a spot at [pitch] in 0..1.
  static double spotCentreHz(double pitch) =>
      bubbleMinHz * powD(bubbleMaxHz / bubbleMinHz, _unit(pitch));

  /// Grain gain of a spot [metres] away: full to 3 m, then `3 / metres`,
  /// with [metres] clamped to 2..6.
  static double spotGain(double metres) => math.min(
    1.0,
    _spotFullMetres / clampD(metres, _spotNearMetres, _spotFarMetres),
  );
}
