import 'dart:math' as math;

import '../../core/param_spec.dart';
import '../../primitives/dsp_math.dart';

/// Every number of the forest recipe and its param mappings. Values marked
/// "tuned" are set by measurement and the listening rounds; the rest are the
/// design doc's recipe.
abstract final class ForestRecipe {
  /// The user controls, in index order.
  static const List<ParamSpec> params = [
    ParamSpec('insects', 'Insects', 0.5),
    ParamSpec('warmth', 'Warmth', 0.5),
    ParamSpec('wind', 'Wind', 0.3),
  ];

  /// Gain on the whole mix (tuned).
  static const double outputTrim = 1.10;

  // Air: low-passed pink noise.

  /// Air level (tuned).
  static const double airGain = 0.0386;
  static const double airLowPassHz = 2000;
  static const double airQ = 0.7071;

  // Leaves: white noise through one band-pass that a slow walk moves.

  /// Leaves level at Wind 1 (tuned).
  static const double leavesGain = 0.212;

  /// Band centre at walk −1 and +1, in Hz.
  static const double leavesLowHz = 2000;
  static const double leavesHighHz = 6000;
  static const double leavesQ = 0.5;

  /// Walk rate range in Hz at walk rate scale 1, and how far the walk moves
  /// the leaves level (`1 + depth × walk`).
  static const double leavesWalkMinHz = 0.05;
  static const double leavesWalkMaxHz = 0.3;
  static const double leavesWalkDepth = 0.8;

  // Rustle: short band-passed noise grains in gusts.

  /// Rustle grain level (tuned).
  static const double rustleGain = 1.83;

  /// Grains per second at gust 1.
  static const double rustleMaxRate = 10.0;

  /// Voices of the rustle pool.
  static const int rustleVoices = 16;

  /// Grain band centre range in Hz and Q range.
  static const double rustleLowHz = 3000;
  static const double rustleHighHz = 7000;
  static const double rustleMinQ = 0.7;
  static const double rustleMaxQ = 1.2;

  /// Grain length range in seconds; attack in seconds, capped at a third of
  /// the grain.
  static const double rustleMinSeconds = 0.020;
  static const double rustleMaxSeconds = 0.100;
  static const double rustleAttackSeconds = 0.005;

  /// Grain level range before [rustleGain], and pan range (±).
  static const double rustleMinLevel = 0.5;
  static const double rustleMaxLevel = 1.0;
  static const double rustlePan = 0.9;

  // Crickets: persistent individuals chirping sine pulses.

  /// Cricket individuals, and how many sound at Insects 0.
  static const int cricketSlots = 12;
  static const int cricketMinCount = 3;

  /// Cricket level.
  static const double cricketGain = 0.2;

  /// Carrier range in Hz.
  static const double cricketLowHz = 3500;
  static const double cricketHighHz = 5500;

  /// Chirps per second, before Warmth.
  static const double cricketMinRate = 1.0;
  static const double cricketMaxRate = 3.0;

  /// Pulses per chirp.
  static const int cricketMinPulses = 3;
  static const int cricketMaxPulses = 6;

  /// Pulse length range in seconds; pulse starts are
  /// `pulsePeriodRatio × pulse length` apart.
  static const double cricketMinPulseSeconds = 0.010;
  static const double cricketMaxPulseSeconds = 0.025;
  static const double pulsePeriodRatio = 1.8;

  /// Chirp gap jitter (±share of the period), and the largest share of the
  /// shortest gap a chirp may fill.
  static const double chirpJitter = 0.05;
  static const double chirpMaxShare = 0.5;

  /// Carrier wobble rate range in Hz and depth (share of the carrier).
  static const double cricketWobbleMinHz = 0.5;
  static const double cricketWobbleMaxHz = 2.0;
  static const double cricketWobbleDepth = 0.005;

  /// Ladder C: share of band noise in a pulse, its Q, the rise in dB over a
  /// chirp, and the pitch droop over a pulse (share of the carrier).
  static const double cricketNoiseShare = 0.10;
  static const double cricketNoiseQ = 8.0;
  static const double chirpRampDb = 0.0;
  static const double pulseDroop = 0.0;

  // Katydids: persistent individuals buzzing band-noise pulses in bursts.

  /// Katydid individuals and level (tuned).
  static const int katydidSlots = 4;
  static const double katydidGain = 0.224;

  /// Band centre range in Hz and Q range.
  static const double katydidLowHz = 6000;
  static const double katydidHighHz = 9000;
  static const double katydidMinQ = 3.0;
  static const double katydidMaxQ = 6.0;

  /// Pulse rate range in Hz; ladder K: pulse length as a share of the pulse
  /// period.
  static const double katydidMinPulseHz = 30;
  static const double katydidMaxPulseHz = 80;
  static const double katydidDuty = 1.0;

  /// Burst length range, and gap range from burst start to burst start, in
  /// seconds.
  static const double katydidMinBurstSeconds = 0.3;
  static const double katydidMaxBurstSeconds = 1.5;
  static const double katydidMinGapSeconds = 2.0;
  static const double katydidMaxGapSeconds = 6.0;

  // Pauses and the group hush.

  /// Chance per second that an individual pauses, and the pause length
  /// range in seconds.
  static const double pauseChancePerSecond = 0.01;
  static const double pauseMinSeconds = 2.0;
  static const double pauseMaxSeconds = 10.0;

  /// Wait before the first group hush, and between later ones, in seconds.
  static const double hushFirstMinSeconds = 12;
  static const double hushFirstMaxSeconds = 30;
  static const double hushMinGapSeconds = 40;
  static const double hushMaxGapSeconds = 120;

  /// Tempo drift toward the neighbours: largest move per minute and largest
  /// distance from the own tempo, both as shares of it.
  static const double driftPerMinute = 0.02;
  static const double driftBand = 0.06;

  // Placement.

  /// Pan range (±) of the individuals.
  static const double panWidth = 0.9;

  /// Distance range in metres; full level up to [fullLevelMetres].
  static const double nearMetres = 2.0;
  static const double farMetres = 20.0;
  static const double fullLevelMetres = 3.0;

  /// Lowest distance gain.
  static const double spotFloor = 0.3;

  /// Air absorption: the tilt corner is `airCornerHzMetres / metres` Hz.
  static const double airCornerHzMetres = 48000;

  /// Chirp rate scale at Warmth 0 and 1.
  static const double warmthMinScale = 0.6;
  static const double warmthMaxScale = 1.5;

  // Strata tables: slot `k`'s stratum of a trait is `table[k]`.

  static const List<int> cricketPanOrder = [
    6,
    2,
    10,
    4,
    8,
    0,
    11,
    5,
    1,
    9,
    3,
    7,
  ];
  static const List<int> cricketMetresOrder = [
    1,
    5,
    3,
    8,
    0,
    6,
    10,
    2,
    7,
    4,
    11,
    9,
  ];
  static const List<int> cricketPitchOrder = [
    7,
    2,
    10,
    5,
    0,
    9,
    3,
    11,
    6,
    1,
    8,
    4,
  ];
  static const List<int> cricketTempoOrder = [
    4,
    9,
    1,
    7,
    11,
    2,
    6,
    0,
    10,
    3,
    8,
    5,
  ];
  static const List<int> cricketLengthOrder = [
    8,
    3,
    11,
    1,
    6,
    9,
    0,
    5,
    2,
    10,
    7,
    4,
  ];

  /// Pulses per chirp of each cricket slot, before [fitChirp].
  static const List<int> cricketPulses = [4, 6, 3, 5, 5, 3, 6, 4, 6, 4, 5, 3];

  static const List<int> katydidPanOrder = [1, 3, 0, 2];
  static const List<int> katydidMetresOrder = [1, 3, 0, 2];
  static const List<int> katydidPitchOrder = [2, 0, 3, 1];
  static const List<int> katydidQOrder = [0, 2, 1, 3];
  static const List<int> katydidPulseOrder = [3, 1, 2, 0];

  // Mappings.

  /// Crickets that sound at [insects]: 3..12, 8 at 0.5.
  static int cricketCount(double insects) =>
      cricketMinCount + (9 * insects + 0.5).floor();

  /// Katydids that sound at [insects]: 0..4, 2 at 0.5.
  static int katydidCount(double insects) => (4 * insects + 0.5).floor();

  /// Cricket chirp rate scale at [warmth]: 0.6..1.5.
  static double chirpRateScale(double warmth) => 0.6 + 0.9 * warmth;

  /// Leaves band centre in Hz at [walk] in −1..1.
  static double leavesHz(double walk) =>
      leavesLowHz * powD(leavesHighHz / leavesLowHz, (1 + walk) / 2);

  /// Leaves level at [wind], before the walk.
  static double leavesLevel(double wind) => leavesGain * wind;

  /// Walk rate scale at [wind]: 0.5..2.
  static double walkRateScale(double wind) => 0.5 + 1.5 * wind;

  /// Gust strength at [wind] and [walk] in −1..1: 0..wind, wind at walk 1.
  static double gust(double wind, double walk) =>
      wind * (1 + leavesWalkDepth * walk) / (1 + leavesWalkDepth);

  /// Rustle grains per second at [gust]: none up to 0.5, [rustleMaxRate] at 1.
  static double rustleRate(double gust) =>
      rustleMaxRate * clampD((gust - 0.5) / 0.5, 0.0, 1.0);

  /// Gain of an individual at [metres] singing at [hz]: distance level and air
  /// tilt in one gain, never below [spotFloor].
  static double spotGain(double metres, double hz) {
    final tilt = hz / (airCornerHzMetres / metres);
    final g =
        math.min(1.0, fullLevelMetres / metres) / math.sqrt(1 + tilt * tilt);
    return g > spotFloor ? g : spotFloor;
  }

  /// Gain that brings table noise (RMS 0.25) through a band-pass at [hz] and
  /// [q] to RMS 1 at [sampleRate]. The band-pass's white-noise power gain is
  /// exactly `α / (1 + α)` with `α = sin(2π·hz/rate) / (2q)` (its `α`).
  static double bandNoiseNorm(double hz, double q, int sampleRate) {
    final alpha = math.sin(2 * math.pi * hz / sampleRate) / (2 * q);
    return 1 / (0.25 * math.sqrt(alpha / (1 + alpha)));
  }

  /// Fits a chirp of [pulses] pulses [pulseSeconds] long into its share of
  /// the shortest gap at [chirpsPerSecond]: drops pulses down to
  /// [cricketMinPulses], then shortens the pulse. Returns the pulses and the
  /// pulse length in seconds.
  static (int, double) fitChirp(
    int pulses,
    double pulseSeconds,
    double chirpsPerSecond,
  ) {
    final limit =
        chirpMaxShare /
        (chirpsPerSecond *
            warmthMaxScale *
            (1 + driftBand) /
            (1 - chirpJitter));
    var n = pulses;
    while (n > cricketMinPulses && _chirpSeconds(n, pulseSeconds) > limit) {
      n--;
    }
    if (_chirpSeconds(n, pulseSeconds) <= limit) return (n, pulseSeconds);
    return (n, limit / ((n - 1) * pulsePeriodRatio + 1));
  }

  static double _chirpSeconds(int pulses, double pulseSeconds) =>
      ((pulses - 1) * pulsePeriodRatio + 1) * pulseSeconds;
}
