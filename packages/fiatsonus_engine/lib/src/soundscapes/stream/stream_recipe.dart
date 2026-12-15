import 'dart:math' as math;

import '../../core/param_spec.dart';
import '../../primitives/dsp_math.dart';

/// Every number of the stream recipe (PLAN K3) and its param mappings. The
/// design doc's stream tables state the same values; change both together.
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
  static const double bubbleGain = 0.260;
  static const double rushGain = 0.226;
  static const double fizzGain = 1.0;
  static const double plopGain = 1.0;
  static const double wetGain = 0.5;
  static const double outputTrim = 1.61;

  // Gurgle: sine bubbles emitted per spot.

  /// Gurgle bubbles per second: `gurgleMinRate + gurgleRateSpan × f^1.5`.
  static const double gurgleMinRate = 15;
  static const double gurgleRateSpan = 105;

  /// Spot centre: `bubbleMinHz × (bubbleMaxHz / bubbleMinHz)^pitch`.
  static const double bubbleMinHz = 500;
  static const double bubbleMaxHz = 2200;

  /// Highest frequency a sine bubble may reach (where it has decayed 20 dB).
  static const double pitchCapHz = 3000;

  /// A pitch run moves within `1 / pitchRunRatio..pitchRunRatio` of the
  /// spot's centre.
  static const double pitchRunRatio = 1.15;

  /// Share of bubbles whose pitch offset is drawn free of the run.
  static const double gurgleFreeShare = 0.35;

  /// Share of a mean gap that every gap between a spot's bubbles keeps.
  static const double gurgleRegularity = 0.4;

  /// Spot rate walk depth at rockiness 0.4: `spotWalkDepth × (0.6 + k)`.
  static const double spotWalkDepth = 0.3;
  static const double spotWalkMinHz = 0.2;
  static const double spotWalkMaxHz = 1.0;

  /// Share of bubbles without a rise.
  static const double bubbleRiseGate = 0.4;

  /// Largest rise factor ξ: the pitch rises at `ξ × damping × f0` Hz/s.
  static const double bubbleRiseMax = 0.12;
  static const double bubbleMaxSeconds = 0.15;
  static const double bubbleAttackSeconds = 0.001;

  /// Bubble levels spread over this many dB below the top.
  static const double bubbleLevelSpreadDb = 10;

  /// Bubbles below [bubbleLevelRefHz] are boosted by
  /// `sqrt(bubbleLevelRefHz / f0)`, at most this much.
  static const double bubbleLevelBoostMax = 1.5;
  static const double bubbleLevelRefHz = 700;

  /// Grain attacks are capped at this share of the grain length.
  static const double grainAttackMaxShare = 1 / 3;

  // Fizz: short band-passed white-noise grains.

  /// Fizz band-pass centre: `fizzMinHz × fizzSpan^r` (2–5 kHz).
  static const double fizzMinHz = 2000;
  static const double fizzSpan = 2.5;
  static const double fizzMinQ = 3;
  static const double fizzMaxQ = 6;
  static const double fizzMinSeconds = 0.006;
  static const double fizzMaxSeconds = 0.018;
  static const double fizzAttackSeconds = 0.002;
  static const double fizzMinLevel = 0.5;
  static const double fizzMaxLevel = 1.0;

  // Plops: a low slap followed by a few rising bubbles.

  /// Unscaled gap between plops; scaled by [plopGapScale].
  static const double plopMinGapSeconds = 1;
  static const double plopMaxGapSeconds = 5;

  /// Slap band-pass centre: `plopSlapBaseHz × plopSlapSpan^r`.
  static const double plopSlapBaseHz = 400;
  static const double plopSlapSpan = 3;
  static const double plopSlapMinQ = 0.7;
  static const double plopSlapMaxQ = 1.0;
  static const double plopSlapMinSeconds = 0.06;
  static const double plopSlapMaxSeconds = 0.15;
  static const double plopSlapMinAttack = 0.006;
  static const double plopSlapMaxAttack = 0.010;
  static const double plopMinLevel = 0.5;
  static const double plopMaxLevel = 1.0;

  /// The first bubble starts this long after the slap.
  static const double plopFirstMinDelay = 0.015;
  static const double plopFirstMaxDelay = 0.040;

  /// Raw first-bubble pitch: `(plopBubbleBaseHz + plopBubbleSpanHz × r) ×
  /// sizeShift(s)`.
  static const double plopBubbleBaseHz = 400;
  static const double plopBubbleSpanHz = 300;

  /// First-bubble level relative to [plopGain].
  static const double plopBubbleRatio = 0.4;

  /// Rise factor ξ of every plop bubble.
  static const double plopBubbleRise = 0.1;

  /// Followers per plop: 1 to this many.
  static const int plopMaxFollowers = 3;

  /// Each follower starts this long after the previous bubble.
  static const double plopFollowMinDelay = 0.025;
  static const double plopFollowMaxDelay = 0.060;

  /// Each follower's raw pitch is the previous one's times a step in
  /// `plopStepMin..plopStepMax`, its level times [plopStepLevel].
  static const double plopStepMin = 1.15;
  static const double plopStepMax = 1.4;
  static const double plopStepLevel = 0.6;

  /// Voices plops can hold at once: two overlapping plops of a slap and
  /// `1 + plopMaxFollowers` bubbles each.
  static const int plopVoicesMax = 10;

  // Rush: three flutter bands, low and mid pink, high white.

  /// Low band centre `rushLowHz × rushShift(s)`; mid band centre
  /// `rushMidHz × sqrt(rushShift(s))`; high band centre fixed.
  static const double rushLowHz = 900;
  static const double rushLowQ = 0.9;
  static const double rushMidHz = 2400;
  static const double rushMidQ = 0.8;
  static const double rushHighHz = 5000;
  static const double rushHighQ = 0.7;
  static const double rushSlowMinHz = 0.1;
  static const double rushSlowMaxHz = 0.5;
  static const double rushSlowDepth = 0.25;
  static const double rushFastMinHz = 3;
  static const double rushFastMaxHz = 9;
  static const double rushFastDepth = 0.35;

  static const double lowPassQ = 0.7071;

  static const double _gurgleRateExponent = 1.5;
  static const double _walkDepthBase = 0.6;
  static const double _sizeShiftBase = 1.5;
  static const double _sizeShiftEnd = 0.55;
  static const double _rushShiftBase = 1.3;
  static const double _rushShiftEnd = 0.7;
  static const double _rushLevelBase = 0.5;
  static const double _rushSizeDb = 1.5;
  static const double _rushPivot = 0.4;
  static const double _rushHighBase = 0.5;
  static const double _rushHighDb = 3;
  static const double _fizzRateBase = 40;
  static const double _fizzRateSpan = 110;
  static const double _plopGapEnd = 1 / 3;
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

  /// Level of the low and mid rush bands for flow [f] and size [s] (−6 dB
  /// at flow 0; 1.5 dB per unit of size above or below 0.4).
  static double rushLevel(double f, double s) =>
      rushGain *
      (_rushLevelBase + (1 - _rushLevelBase) * _unit(f)) *
      dbToGain(_rushSizeDb * (_unit(s) - _rushPivot));

  /// Factor on the rush level for the high band at rockiness [k].
  static double rushHighGain(double k) =>
      _rushHighBase * dbToGain(_rushHighDb * (_unit(k) - _rushPivot));

  /// Factor on the low rush band centre for size [s] (the mid band takes
  /// its square root).
  static double rushShift(double s) =>
      _rushShiftBase * powD(_rushShiftEnd / _rushShiftBase, _unit(s));

  /// Factor on bubble pitch for size [s].
  static double sizeShift(double s) =>
      _sizeShiftBase * powD(_sizeShiftEnd / _sizeShiftBase, _unit(s));

  /// Highest spot centre: a centre here, at the top of its run and with the
  /// largest rise, reaches [pitchCapHz] once it has decayed 20 dB.
  static double get spotCentreCapHz =>
      pitchCapHz / (pitchRunRatio * (1 + math.ln10 * bubbleRiseMax));

  /// Bubble centre of a spot at [pitch] for size [s], capped at
  /// [spotCentreCapHz].
  static double gurgleCentreHz(double pitch, double s) =>
      math.min(spotCentreHz(pitch) * sizeShift(s), spotCentreCapHz);

  /// Fizz grains per second for flow [f].
  static double fizzRate(double f) => _fizzRateBase + _fizzRateSpan * _unit(f);

  /// Factor on every plop gap for rockiness [k].
  static double plopGapScale(double k) => powD(_plopGapEnd, _unit(k));

  /// [hz] lowered, if needed, so a bubble rising with factor [xi] reaches at
  /// most [pitchCapHz] once it has decayed 20 dB.
  static double capPitch(double hz, double xi) =>
      math.min(hz, pitchCapHz / (1 + math.ln10 * xi));

  /// Depth of each spot's rate walk for rockiness [k].
  static double walkDepth(double k) =>
      spotWalkDepth * (_walkDepthBase + _unit(k));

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

  /// Level of a bubble at [f0] Hz for a uniform [levelR] in 0..1: up to
  /// [bubbleLevelSpreadDb] below the top, boosted below [bubbleLevelRefHz].
  static double bubbleLevel(double levelR, double f0) =>
      dbToGain(-bubbleLevelSpreadDb * math.sqrt(_unit(levelR))) *
      math.min(bubbleLevelBoostMax, math.sqrt(bubbleLevelRefHz / f0));

  /// Grain gain of a spot [metres] away: full to 3 m, then `3 / metres`,
  /// with [metres] clamped to 2..6.
  static double spotGain(double metres) => math.min(
    1.0,
    _spotFullMetres / clampD(metres, _spotNearMetres, _spotFarMetres),
  );
}
