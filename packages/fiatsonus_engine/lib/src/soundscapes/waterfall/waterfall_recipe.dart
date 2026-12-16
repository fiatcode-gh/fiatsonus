import 'dart:math' as math;

import '../../core/param_spec.dart';
import '../../primitives/dsp_math.dart';

/// Every number of the waterfall recipe (PLAN 4.5) and its param mappings.
/// The design doc's waterfall tables state the same values; change both
/// together.
abstract final class WaterfallRecipe {
  /// The user controls, in index order.
  static const List<ParamSpec> params = [
    ParamSpec('height', 'Height', 0.5),
    ParamSpec('spray', 'Spray', 0.4),
    ParamSpec('width', 'Width', 0.7),
    ParamSpec('distance', 'Distance', 0.4),
  ];

  static const int heightIndex = 0;
  static const int sprayIndex = 1;
  static const int widthIndex = 2;
  static const int distanceIndex = 3;

  // Tunable constants: changed only by the listening loop (PLAN section 8).
  static const double roarGain = 1.0;
  static const double bodyGain = 1.0;
  static const double sprayGain = 1.0;
  static const double textureGain = 1.4;
  static const double textureDistanceDb = -12.0;
  static const double wetGain = 0.5;
  static const double outputTrim = 0.709;
  static const double motionGain = 0.298;
  static const double weightGain = 0.587;
  static const double poolGain = 0.186;

  /// Depth of the clump walk on the texture rate; 0 keeps the rate constant.
  static const double clumpDepth = 0.5;
  static const double motionSlowDepth = 0.6;
  static const double motionFastDepth = 0.3;

  /// Highest pool bubble pitch; [poolHz] spans `poolMinHz..poolMaxHz`.
  static const double poolMaxHz = 1200;

  // Structural constants.
  static const double pinkMix = 0.7;
  static const double whiteMix = 0.3;
  static const double roarHighPassHz = 80;
  static const double sprayHighPassHz = 4000;
  static const double bedQ = 0.7071;

  static const double roarWalkMinHz = 0.02;
  static const double roarWalkMaxHz = 0.05;
  static const double roarWalkDepth = 0.04;
  static const double sprayWalkMinHz = 0.1;
  static const double sprayWalkMaxHz = 0.4;
  static const double sprayWalkDepth = 0.15;

  /// Motion band centres; band i sounds at `motionLevel(i)`.
  static const List<double> motionHz = [500, 1600, 4500];

  /// Motion band levels relative to [motionGain].
  static const List<double> motionRelativeGains = [1.0, 1.0, 0.7];
  static const double motionQ = 1.0;
  static const double motionSlowMinHz = 0.3;
  static const double motionSlowMaxHz = 2;
  static const double motionFastMinHz = 4;
  static const double motionFastMaxHz = 12;

  static const double weightHz = 380;
  static const double weightQ = 0.7;
  static const double weightSlowMinHz = 0.3;
  static const double weightSlowMaxHz = 1;
  static const double weightSlowDepth = 0.2;

  static const double poolMinHz = 300;
  static const double poolMaxSeconds = 0.12;

  /// A pool bubble rises by `xi × damping × f0` Hz/s, xi uniform in
  /// `0..poolRiseMax`.
  static const double poolRiseMax = 0.1;

  /// Target attack; [poolAttack] rounds it to whole half periods.
  static const double poolAttackSeconds = 0.001;

  static const double clumpWalkMinHz = 0.5;
  static const double clumpWalkMaxHz = 3.0;

  /// Voice pool capacities: texture grains and pool bubbles.
  static const int textureVoices = 35;
  static const int poolVoices = 29;

  /// Grain band-pass centre: `grainBaseHz × grainSpanFactor^r`, r in 0..1.
  static const double grainBaseHz = 800;
  static const double grainSpanFactor = 5;
  static const double grainMinQ = 0.7;
  static const double grainMaxQ = 1.2;
  static const double grainMinSeconds = 0.005;
  static const double grainMaxSeconds = 0.030;
  static const double grainMinAttack = 0.0015;
  static const double grainMaxAttack = 0.002;

  /// The attack never takes more than this share of a grain's length.
  static const double grainAttackMaxShare = 1 / 3;
  static const double grainMinLevel = 0.6;
  static const double grainMaxLevel = 1.0;

  /// Grains pan uniformly in `-grainPan..grainPan`.
  static const double grainPan = 0.9;

  static const double _roarLowPassBaseHz = 6000;
  static const double _roarLowPassSpanHz = 4000;
  static const double _bodyLowPassBaseHz = 250;
  static const double _bodyLowPassSpanHz = -130;
  static const double _bodyLevelBase = 0.3;
  static const double _bodyLevelSpan = 0.7;
  static const double _textureRateBase = 100;
  static const double _textureRateSpan = 300;
  static const double _distanceLowPassHz = 12000;
  static const double _distanceLowPassRatio = 0.125;
  static const double _reverbSendBase = 0.1;
  static const double _reverbSendSpan = 0.5;
  static const double _distanceLevelDb = -12.0;

  static double _unit(double x) => clampD(x, 0.0, 1.0);

  /// Roar low-pass for height [h].
  static double roarLowPassHz(double h) =>
      _roarLowPassBaseHz + _roarLowPassSpanHz * _unit(h);

  /// Body low-pass for height [h].
  static double bodyLowPassHz(double h) =>
      _bodyLowPassBaseHz + _bodyLowPassSpanHz * _unit(h);

  /// Body gain for height [h].
  static double bodyLevel(double h) =>
      bodyGain * (_bodyLevelBase + _bodyLevelSpan * _unit(h));

  /// Texture grains per second for height [h].
  static double textureRate(double h) =>
      _textureRateBase + _textureRateSpan * _unit(h);

  /// Spray gain before its random walk, for spray [s]; 0 switches it off.
  static double sprayLevel(double s) => sprayGain * _unit(s);

  /// Gain of motion band [i] (0..2).
  static double motionLevel(int i) => motionGain * motionRelativeGains[i];

  /// Weight band gain for height [h].
  static double weightLevel(double h) => weightGain * (0.3 + 0.7 * _unit(h));

  /// Pool bubbles per second for height [h].
  static double poolRate(double h) => 30 + 40 * _unit(h);

  /// Pool bus gain for distance [d]; fades like the texture.
  static double poolLevel(double d) =>
      poolGain * dbToGain(textureDistanceDb * _unit(d));

  /// Pool bubble pitch: `poolMinHz × (poolMaxHz / poolMinHz)^r`, r in 0..1.
  static double poolHz(double r) =>
      poolMinHz * powD(poolMaxHz / poolMinHz, _unit(r));

  /// Attack of a phase-0 pool bubble at [hz]: the whole number of half
  /// periods (at least one) nearest [poolAttackSeconds], so its mean stays
  /// near zero.
  static double poolAttack(double hz) =>
      math.max(1, (2 * hz * poolAttackSeconds).round()) / (2 * hz);

  /// Texture bus gain for distance [d].
  static double textureLevel(double d) =>
      textureGain * dbToGain(textureDistanceDb * _unit(d));

  /// Whole-mix low-pass for distance [d].
  static double distanceLowPassHz(double d) =>
      _distanceLowPassHz * powD(_distanceLowPassRatio, _unit(d));

  /// Reverb send for distance [d].
  static double reverbSend(double d) =>
      _reverbSendBase + _reverbSendSpan * _unit(d);

  /// Output gain for distance [d].
  static double outputGain(double d) =>
      outputTrim * dbToGain(_distanceLevelDb * _unit(d));
}
