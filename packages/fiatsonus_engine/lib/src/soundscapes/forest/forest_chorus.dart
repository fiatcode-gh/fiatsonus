import '../../primitives/dsp_math.dart';
import '../../primitives/event_scheduler.dart';
import '../../primitives/rng.dart';
import 'forest_individuals.dart';
import 'forest_recipe.dart';

/// When each cricket chirps and each katydid bursts: tempo, jitter, pauses,
/// the group hush and tempo drift. Timing only; it makes no sound and knows
/// nothing of Insects or solo, so every individual's timeline is the same
/// whatever is heard.
///
/// Per block: [advance] once, then [nextChirp] / [nextBurst] for every
/// individual until each returns -1.
final class ForestChorus {
  static const int _c = ForestRecipe.cricketSlots;
  static const int _k = ForestRecipe.katydidSlots;

  final ForestIndividuals _individuals;
  final EventScheduler _hush;
  final List<EventScheduler> _chirpTimers;
  final List<Rng> _chirpValues;
  final List<Rng> _cricketHush;
  final List<EventScheduler> _burstTimers;
  final List<Rng> _burstValues;
  final List<Rng> _katydidHush;

  /// Seconds of pause left per individual, crickets then katydids; > 0 =
  /// paused.
  final List<double> _pauseLeft = List<double>.filled(_c + _k, 0);

  /// Drift per cricket as a share of its own tempo.
  final List<double> _drift = List<double>.filled(_c, 0);
  final List<double> _tempo;
  final List<double> _burstSeconds = List<double>.filled(_k, 0);

  int _sampleRate = 48000;
  bool _hushedOnce = false;

  ForestChorus(int seed, ForestIndividuals individuals)
    : _individuals = individuals,
      _hush = EventScheduler(
        Rng(Rng.mix(seed, 7)),
        minSeconds: ForestRecipe.hushFirstMinSeconds,
        maxSeconds: ForestRecipe.hushFirstMaxSeconds,
      ),
      _chirpTimers = List<EventScheduler>.generate(_c, (k) {
        final p = 1 / individuals.crickets[k].chirpsPerSecond;
        return EventScheduler(
          Rng(Rng.mix(seed, 100 + k)),
          minSeconds: (1 - ForestRecipe.chirpJitter) * p,
          maxSeconds: (1 + ForestRecipe.chirpJitter) * p,
        );
      }),
      _chirpValues = List<Rng>.generate(_c, (k) => Rng(Rng.mix(seed, 120 + k))),
      _cricketHush = List<Rng>.generate(_c, (k) => Rng(Rng.mix(seed, 160 + k))),
      _burstTimers = List<EventScheduler>.generate(
        _k,
        (j) => EventScheduler(
          Rng(Rng.mix(seed, 200 + j)),
          minSeconds: ForestRecipe.katydidMinGapSeconds,
          maxSeconds: ForestRecipe.katydidMaxGapSeconds,
        ),
      ),
      _burstValues = List<Rng>.generate(_k, (j) => Rng(Rng.mix(seed, 220 + j))),
      _katydidHush = List<Rng>.generate(_k, (j) => Rng(Rng.mix(seed, 260 + j))),
      _tempo = List<double>.generate(
        _c,
        (k) => individuals.crickets[k].chirpsPerSecond,
      );

  /// Stores the sample rate and makes every timer's wait restart clean.
  void prepare(int sampleRate) {
    _sampleRate = sampleRate;
    _hush.prepare(sampleRate);
    for (final t in _chirpTimers) {
      t.prepare(sampleRate);
    }
    for (final t in _burstTimers) {
      t.prepare(sampleRate);
    }
  }

  /// Steps pauses, the hush timer and tempo drift by one block of [frames];
  /// [chirpRateScale] is Warmth's factor on the cricket chirp rate.
  void advance(int frames, double chirpRateScale) {
    final seconds = frames / _sampleRate;
    for (var i = 0; i < _c + _k; i++) {
      if (_pauseLeft[i] > 0) _pauseLeft[i] -= seconds;
    }
    while (_hush.nextStart(frames) >= 0) {
      _startHush();
    }
    _driftTempos(seconds);
    final scale = 1 / chirpRateScale;
    for (final t in _chirpTimers) {
      t.scale = scale;
    }
  }

  /// Offset in `[0, frames)` of the next chirp of [cricket] that sounds in
  /// this block, or -1 when none is left. Call until it returns -1.
  int nextChirp(int cricket, int frames) {
    if (_pauseLeft[cricket] > 0) return -1;
    final timer = _chirpTimers[cricket];
    final at = timer.nextStart(frames);
    if (at < 0) return -1;
    final values = _chirpValues[cricket];
    final roll = values.nextDouble();
    final length = values.range(
      ForestRecipe.pauseMinSeconds,
      ForestRecipe.pauseMaxSeconds,
    );
    final p = 1 / _tempo[cricket];
    timer.setGap(
      (1 - ForestRecipe.chirpJitter) * p,
      (1 + ForestRecipe.chirpJitter) * p,
    );
    if (roll < ForestRecipe.pauseChancePerSecond * p) {
      _pause(cricket, timer, length);
      return -1;
    }
    return at;
  }

  /// Offset in `[0, frames)` of the next burst of [katydid] that sounds in
  /// this block, or -1 when none is left. Call until it returns -1.
  int nextBurst(int katydid, int frames) {
    final i = _c + katydid;
    if (_pauseLeft[i] > 0) return -1;
    final timer = _burstTimers[katydid];
    final at = timer.nextStart(frames);
    if (at < 0) return -1;
    final values = _burstValues[katydid];
    final roll = values.nextDouble();
    final length = values.range(
      ForestRecipe.pauseMinSeconds,
      ForestRecipe.pauseMaxSeconds,
    );
    _burstSeconds[katydid] = values.range(
      ForestRecipe.katydidMinBurstSeconds,
      ForestRecipe.katydidMaxBurstSeconds,
    );
    const meanGap =
        (ForestRecipe.katydidMinGapSeconds +
            ForestRecipe.katydidMaxGapSeconds) /
        2;
    if (roll < ForestRecipe.pauseChancePerSecond * meanGap) {
      _pause(i, timer, length);
      return -1;
    }
    return at;
  }

  /// Length in seconds of the burst [nextBurst] just returned for [katydid].
  double burstSeconds(int katydid) => _burstSeconds[katydid];

  bool cricketPaused(int cricket) => _pauseLeft[cricket] > 0;

  bool katydidPaused(int katydid) => _pauseLeft[_c + katydid] > 0;

  /// Chirps per second of [cricket] with drift, before Warmth.
  double tempo(int cricket) => _tempo[cricket];

  /// Pauses individual [i] for at least [seconds]; a pause already longer
  /// stays. A fresh pause freezes [timer] so its wait restarts clean.
  void _pause(int i, EventScheduler timer, double seconds) {
    if (!(_pauseLeft[i] > 0)) timer.prepare(_sampleRate);
    if (seconds > _pauseLeft[i]) _pauseLeft[i] = seconds;
  }

  void _startHush() {
    if (!_hushedOnce) {
      _hushedOnce = true;
      _hush.setGap(
        ForestRecipe.hushMinGapSeconds,
        ForestRecipe.hushMaxGapSeconds,
      );
    }
    for (var k = 0; k < _c; k++) {
      _pause(
        k,
        _chirpTimers[k],
        _cricketHush[k].range(
          ForestRecipe.pauseMinSeconds,
          ForestRecipe.pauseMaxSeconds,
        ),
      );
    }
    for (var j = 0; j < _k; j++) {
      _pause(
        _c + j,
        _burstTimers[j],
        _katydidHush[j].range(
          ForestRecipe.pauseMinSeconds,
          ForestRecipe.pauseMaxSeconds,
        ),
      );
    }
  }

  /// Moves each cricket's tempo, in slot order, toward the mean of its two
  /// pan neighbours, within [ForestRecipe.driftBand] of its own tempo and
  /// at most [ForestRecipe.driftPerMinute] per minute.
  void _driftTempos(double seconds) {
    const band = ForestRecipe.driftBand;
    final step = ForestRecipe.driftPerMinute * seconds / 60;
    final crickets = _individuals.crickets;
    for (var k = 0; k < _c; k++) {
      final own = crickets[k].chirpsPerSecond;
      final mean =
          (_tempo[_individuals.neighbour(k, 0)] +
              _tempo[_individuals.neighbour(k, 1)]) /
          2;
      final target = clampD(mean / own - 1, -band, band);
      final d = _drift[k];
      final moved = target > d
          ? (target - d < step ? target : d + step)
          : (d - target < step ? target : d - step);
      _drift[k] = moved;
      _tempo[k] = own * (1 + moved);
    }
  }
}
