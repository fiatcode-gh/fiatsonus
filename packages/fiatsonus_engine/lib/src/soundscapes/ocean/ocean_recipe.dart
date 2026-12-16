import 'dart:math' as math;

import '../../core/param_spec.dart';
import '../../primitives/dsp_math.dart';
import '../common/bubble.dart';
import 'wave_sets.dart';

/// Every number of the ocean recipe (PLAN D2) and its param mappings. The
/// design doc's ocean tables state the same values; change both together.
abstract final class OceanRecipe {
  /// The user controls, in index order.
  static const List<ParamSpec> params = [
    ParamSpec('size', 'Wave size', 0.5),
    ParamSpec('rhythm', 'Wave rhythm', 0.5),
    ParamSpec('distance', 'Distance', 0.3),
    ParamSpec('beach', 'Beach', 0.0),
    ParamSpec('wind', 'Wind', 0.2),
  ];

  static const int sizeIndex = 0;
  static const int rhythmIndex = 1;
  static const int distanceIndex = 2;
  static const int beachIndex = 3;
  static const int windIndex = 4;

  // Tunable constants: set by measurement, then only by the listening loop.
  static const double waveGain = 1.0;
  static const double thumpGain = 0.4;
  static const double swellGain = 0.0268;
  static const double foamGain = 0.137;
  static const double pebbleGain = 3.48;
  static const double windGain = 0.36;
  static const double wetGain = 0.5;
  static const double outputTrim = 5.13;

  // Timing.
  static const double firstGapMinSeconds = 0.5;
  static const double firstGapMaxSeconds = 3.0;
  static const double gapMinSeconds = 6.0;
  static const double gapMaxSeconds = 14.0;

  /// The gap after a calm wave is this much longer.
  static const double calmGapFactor = 1.25;

  // Sets: run lengths per kind, inclusive.
  static const int normalRunMin = 4;
  static const int normalRunMax = 8;
  static const int setRunMin = 2;
  static const int setRunMax = 3;
  static const int calmRunMin = 2;
  static const int calmRunMax = 3;

  // Size draws per kind, before `sizeScale`.
  static const double normalSizeMin = 0.4;
  static const double normalSizeMax = 0.8;
  static const double setSizeMin = 0.8;
  static const double setSizeMax = 1.0;
  static const double calmSizeMin = 0.4;
  static const double calmSizeMax = 0.55;

  // Wave phases.
  static const double buildMinSeconds = 1.5;
  static const double buildMaxSeconds = 4.0;
  static const double breakMinSeconds = 0.3;
  static const double breakMaxSeconds = 1.0;
  static const double washMinSeconds = 3.0;
  static const double washMaxSeconds = 7.0;

  /// Longest wave: longest build + break + wash.
  static const double maxWaveSeconds =
      buildMaxSeconds + breakMaxSeconds + washMaxSeconds;

  /// Break rise `R = min(breakRiseSeconds, break / 2)`; a spilling wave
  /// rises over `spillRiseFactor × breakRiseSeconds` under the same cap.
  static const double breakRiseSeconds = 0.12;

  /// Share of waves that spill: slower rise, duller break, no thump.
  static const double spillShare = 0.35;

  /// Factor on [breakRiseSeconds] for a spilling wave.
  static const double spillRiseFactor = 3;

  /// Factor on the break low-pass target of a spilling wave.
  static const double spillBreakHzFactor = 0.7;

  /// Wave pan centres are uniform in `-panCentre..panCentre`.
  static const double panCentre = 0.4;

  // Wave filters and shapes.
  static const double buildStartHz = 300;

  /// The build low-pass rises `buildStartHz × buildSweepRatio^(t/B)`.
  static const double buildSweepRatio = 5;
  static const double breakStartHz = 1500;

  /// Break low-pass target: `breakBaseHz × breakSpanFactor^r`, r in 0..1.
  static const double breakBaseHz = 3000;
  static const double breakSpanFactor = 8 / 3;
  static const double washEndMinHz = 2000;
  static const double washEndMaxHz = 3000;
  static const double lowPassQ = 0.7071;
  static const double buildLevel = 0.3;
  static const double whiteMix = 0.5;

  /// White-noise amount at the wash end.
  static const double washWhiteEnd = 0.5;

  /// Pink-noise amount after the break rise.
  static const double surfPink = 0.5;

  /// Pink-noise amount at the wash end; the wash moves from [surfPink] to it.
  static const double washPinkEnd = 0.25;

  /// Exponent of the wash level `(1 − x)^washCurve`.
  static const double washCurve = 1.6;

  /// Height of the backwash bump added to the wash level.
  static const double backwashLevel = 0.25;

  /// Wash progress at the backwash peak.
  static const double backwashCentre = 0.68;

  /// Half width of the backwash bump in wash progress; `bump(1) = 0`.
  static const double backwashHalfWidth = 0.22;

  /// Depth of the pink and white roughness walks; 0 in the build, full at
  /// the break peak, fading over the wash.
  static const double roughDepth = 0.15;

  // Roughness walk rates.
  static const double roughMinHz = 5;
  static const double roughMaxHz = 15;

  // Thump.
  static const double thumpLowPassHz = 90;
  static const double thumpAttackSeconds = 0.03;
  static const double thumpDecayMinSeconds = 0.5;
  static const double thumpDecayMaxSeconds = 1.0;

  /// Only waves whose kind draw is at least this may thump.
  static const double thumpMinDraw = 0.8;

  // Far surf: an always-on pink band behind the waves.
  static const double farSurfGain = 0.0193;
  static const double farSurfHz = 600;
  static const double farSurfQ = 0.5;
  static const double farSurfSlowMinHz = 0.05;
  static const double farSurfSlowMaxHz = 0.15;
  static const double farSurfSlowDepth = 0.3;
  static const double farSurfFastMinHz = 4;
  static const double farSurfFastMaxHz = 12;
  static const double farSurfFastDepth = 0.0;

  // Swell bed.
  static const double swellLowPassHz = 150;

  // Foam: bubble grains, rising sine tones.
  static const double foamMaxRate = 160;

  /// Foam drive in the break: `size × foamBreak × s`.
  static const double foamBreak = 1.0;

  /// Bubble frequency: `bubbleMinHz × (bubbleMaxHz / bubbleMinHz)^r`.
  static const double bubbleMinHz = 400;
  static const double bubbleMaxHz = 900;

  /// Bubble rise in Hz per second: `bubbleRise × damping × f0`.
  static const double bubbleRise = 0.15;

  /// Factor on [bubbleDamping].
  static const double bubbleDampingScale = 0.7;
  static const double bubbleAttackSeconds = 0.0005;

  /// Longest bubble grain.
  static const double bubbleMaxSeconds = 0.18;
  static const double foamMinLevel = 0.6;
  static const double foamMaxLevel = 1.0;

  // Pebble grains.

  /// Pebble band-pass centre: `pebbleBaseHz × pebbleSpanFactor^r`.
  static const double pebbleBaseHz = 800;
  static const double pebbleSpanFactor = 2.5;
  static const double pebbleMinQ = 1.5;
  static const double pebbleMaxQ = 2.5;
  static const double pebbleMinSeconds = 0.005;
  static const double pebbleMaxSeconds = 0.012;
  static const double pebbleAttack = 0.002;
  static const double pebbleMinLevel = 0.5;
  static const double pebbleMaxLevel = 1.0;

  /// Weight of the uprush drive `size × (1 − x)²` in the pebble drive.
  static const double pebbleUprushWeight = 0.3;

  /// Weight of the backwash drive `size × backwashBump(x)` in the pebble
  /// drive.
  static const double pebbleBackwashWeight = 1.0;

  /// Grain attacks are capped at this share of the grain length.
  static const double grainAttackMaxShare = 1 / 3;

  /// Grain pans are uniform in `-grainPan..grainPan`.
  static const double grainPan = 0.9;

  // Wind.

  /// Wind band-pass centre: `windCentreHz × (1 + windWalkSpan × walk)`.
  static const double windCentreHz = 500;
  static const double windWalkSpan = 0.4;
  static const double windQ = 1.4;
  static const double windWalkMinHz = 0.015;
  static const double windWalkMaxHz = 0.06;
  static const double windWalkDepth = 0.95;

  /// Wave slots; see [maxWaveSeconds].
  static const int maxWaves = 3;

  static const double _sizeScaleBase = 0.25;
  static const double _sizeScaleSpan = 0.75;
  static const double _thumpChanceBase = 0.2;
  static const double _thumpChanceSpan = 0.6;
  static const double _gapScaleBase = 1.4;
  static const double _gapScaleRatio = 0.5;
  static const double _distanceLowPassHz = 12000;
  static const double _distanceLowPassRatio = 0.125;
  static const double _reverbSendBase = 0.1;
  static const double _reverbSendSpan = 0.5;
  static const double _distanceLevelDb = -12.0;
  static const double _grainDistanceDb = -18.0;
  static const double _pebbleRateBase = 100;
  static const double _pebbleRateSpan = 400;

  static double _unit(double x) => clampD(x, 0.0, 1.0);

  /// Lowest kind draw of a [kind] wave.
  static double sizeMin(WaveKind kind) => switch (kind) {
    WaveKind.normal => normalSizeMin,
    WaveKind.set => setSizeMin,
    WaveKind.calm => calmSizeMin,
  };

  /// Highest kind draw of a [kind] wave.
  static double sizeMax(WaveKind kind) => switch (kind) {
    WaveKind.normal => normalSizeMax,
    WaveKind.set => setSizeMax,
    WaveKind.calm => calmSizeMax,
  };

  /// Factor on the gap bounds after a [kind] wave.
  static double gapFactor(WaveKind kind) =>
      kind == WaveKind.calm ? calmGapFactor : 1.0;

  /// Shortest run of [kind] waves.
  static int runMin(WaveKind kind) => switch (kind) {
    WaveKind.normal => normalRunMin,
    WaveKind.set => setRunMin,
    WaveKind.calm => calmRunMin,
  };

  /// Longest run of [kind] waves.
  static int runMax(WaveKind kind) => switch (kind) {
    WaveKind.normal => normalRunMax,
    WaveKind.set => setRunMax,
    WaveKind.calm => calmRunMax,
  };

  /// Factor from a kind draw to the wave size, for wave size [s].
  static double sizeScale(double s) =>
      _sizeScaleBase + _sizeScaleSpan * _unit(s);

  /// Chance that a wave with a large enough draw thumps, for wave size [s].
  static double thumpChance(double s) =>
      _thumpChanceBase + _thumpChanceSpan * _unit(s);

  /// Factor on every gap for wave rhythm [r].
  static double gapScale(double r) =>
      _gapScaleBase * powD(_gapScaleRatio, _unit(r));

  /// Whole-mix low-pass for distance [d].
  static double distanceLowPassHz(double d) =>
      _distanceLowPassHz * powD(_distanceLowPassRatio, _unit(d));

  /// Reverb send for distance [d].
  static double reverbSend(double d) =>
      _reverbSendBase + _reverbSendSpan * _unit(d);

  /// Output gain for distance [d].
  static double outputGain(double d) =>
      outputTrim * dbToGain(_distanceLevelDb * _unit(d));

  /// Grain bus gain (foam and pebble) for distance [d].
  static double grainDistanceGain(double d) =>
      dbToGain(_grainDistanceDb * _unit(d));

  /// Damping per second of a bubble at [hz] (van den Doel 2005, for a bubble
  /// of radius 3/[hz] m), times [bubbleDampingScale].
  static double bubbleDamping(double hz) =>
      bubbleDampingScale * Bubble.damping(hz);

  /// Length of a bubble at [hz]: the time its decay takes to reach the
  /// envelope floor (−80 dB), capped at [bubbleMaxSeconds].
  static double bubbleSeconds(double hz) =>
      Bubble.seconds(hz, bubbleDampingScale, bubbleMaxSeconds);

  /// Pebble grains per second at full wash drive, for beach [b]; 0 when
  /// [b] is 0.
  static double pebbleRate(double b) {
    final u = _unit(b);
    return u > 0 ? _pebbleRateBase + _pebbleRateSpan * u : 0.0;
  }

  /// Pebble grain level for beach [b].
  static double pebbleLevel(double b) => pebbleGain * _unit(b);

  /// Wind level for wind [w]; 0 switches the layer off.
  static double windLevel(double w) => windGain * _unit(w);

  /// Backwash shape at wash progress [x]: a raised cosine of half width
  /// [backwashHalfWidth] around [backwashCentre], 1 at the centre, 0 outside
  /// it and for NaN.
  static double backwashBump(double x) {
    final d = (x - backwashCentre) / backwashHalfWidth;
    return d > -1.0 && d < 1.0 ? 0.5 * (1.0 + math.cos(math.pi * d)) : 0.0;
  }

  /// Wind band-pass centre for a walk value in -1..1.
  static double windBandHz(double walk) =>
      windCentreHz * (1.0 + windWalkSpan * walk);
}
