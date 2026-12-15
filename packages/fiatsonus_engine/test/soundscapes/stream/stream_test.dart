import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fiatsonus_engine/src/core/engine_constants.dart';
import 'package:fiatsonus_engine/src/primitives/noise_table.dart';
import 'package:fiatsonus_engine/src/primitives/rng.dart';
import 'package:fiatsonus_engine/src/soundscapes/stream/stream_recipe.dart';
import 'package:fiatsonus_engine/src/soundscapes/stream/stream_soundscape.dart';
import 'package:fiatsonus_engine/src/tooling/texture_metrics.dart';
import 'package:test/test.dart';

import '../../checks/soundscape_checks.dart';
import '../../support/signals.dart';
import '../../support/spot_windows.dart';

const _rates = [44100, 48000];

const _grains = {StreamLayer.gurgle, StreamLayer.fizz, StreamLayer.plops};

final _seed = Rng.mix(1, 100);
final _banks = <int, NoiseBank>{};

NoiseBank _bank(int rate) =>
    _banks.putIfAbsent(rate, () => NoiseBank(rate, Rng.mix(1, 1)));

StreamSoundscape _make(
  int rate, {
  Set<StreamLayer>? solo,
  int? spot,
  int? seed,
  Map<String, double> params = const {},
}) {
  final s = StreamSoundscape(solo: solo, spot: spot)
    ..prepare(rate, seed ?? _seed, _bank(rate));
  params.forEach(s.setParam);
  return s;
}

/// Whole blocks covering [seconds] at [rate].
int _blocks(int rate, double seconds) => (seconds * rate / kBlockFrames).ceil();

/// Sample index of [seconds] at [rate].
int _at(int rate, double seconds) => (seconds * rate).round();

/// Seconds of one block at [rate].
double _block(int rate) => kBlockFrames / rate;

/// Renders [blocks] full blocks into fresh zeroed buffers and returns them
/// joined.
(Float32List, Float32List) _render(StreamSoundscape s, int blocks) {
  final left = Float32List(blocks * kBlockFrames);
  final right = Float32List(blocks * kBlockFrames);
  final bl = Float32List(kBlockFrames);
  final br = Float32List(kBlockFrames);
  for (var b = 0; b < blocks; b++) {
    bl.fillRange(0, kBlockFrames, 0.0);
    br.fillRange(0, kBlockFrames, 0.0);
    s.render(bl, br, kBlockFrames);
    left.setAll(b * kBlockFrames, bl);
    right.setAll(b * kBlockFrames, br);
  }
  return (left, right);
}

/// Renders [blocks] blocks into one scratch pair (output discarded), calling
/// [after] with the block index after each block.
void _run(StreamSoundscape s, int blocks, [void Function(int block)? after]) {
  final bl = Float32List(kBlockFrames);
  final br = Float32List(kBlockFrames);
  for (var b = 0; b < blocks; b++) {
    s.render(bl, br, kBlockFrames);
    after?.call(b);
  }
}

/// Renders [blocks] fresh blocks of every scape in [parts] and of [whole] in
/// lockstep and returns the largest per-sample distance between the sum of
/// the parts and the whole.
double _sumError(
  StreamSoundscape whole,
  List<StreamSoundscape> parts,
  int blocks,
) {
  final wl = Float32List(kBlockFrames);
  final wr = Float32List(kBlockFrames);
  final pl = Float32List(kBlockFrames);
  final pr = Float32List(kBlockFrames);
  var worst = 0.0;
  for (var b = 0; b < blocks; b++) {
    wl.fillRange(0, kBlockFrames, 0.0);
    wr.fillRange(0, kBlockFrames, 0.0);
    pl.fillRange(0, kBlockFrames, 0.0);
    pr.fillRange(0, kBlockFrames, 0.0);
    whole.render(wl, wr, kBlockFrames);
    for (final p in parts) {
      p.render(pl, pr, kBlockFrames);
    }
    for (var i = 0; i < kBlockFrames; i++) {
      worst = math.max(worst, (wl[i] - pl[i]).abs());
      worst = math.max(worst, (wr[i] - pr[i]).abs());
    }
  }
  return worst;
}

double _rmsStereo(Float32List l, Float32List r, int from, int to) {
  final a = rms(Float32List.sublistView(l, from, to));
  final b = rms(Float32List.sublistView(r, from, to));
  return math.sqrt((a * a + b * b) / 2);
}

/// Sign changes per sample of [x] over `[from, to)`.
double _zeroCrossingRate(Float32List x, int from, int to) {
  var n = 0;
  for (var i = from + 1; i < to; i++) {
    if ((x[i - 1] < 0) != (x[i] < 0)) n++;
  }
  return n / (to - from);
}

/// Texture of the rush solo through the master at 48 kHz, 10–70 s, at
/// [params], with the low corner at [lowHz].
TextureMetrics _rushTexture({
  Map<String, double> params = const {},
  double lowHz = 500,
}) {
  final run = renderMaster(
    StreamSoundscape(solo: {StreamLayer.rush}),
    rate: 48000,
    seconds: 70,
    params: params,
  );
  return measureTexture(run.out, 48000, run.at(10), run.at(70), lowHz: lowHz);
}

/// Standard deviation in dB of the 100 ms frame levels of 16-bit
/// interleaved stereo [out] over frames `[from, to)`.
double _frameLevelStdDb(Int16List out, int rate, int from, int to) {
  final size = rate ~/ 10;
  final levels = <double>[];
  for (var start = from; start + size <= to; start += size) {
    var sum = 0.0;
    for (var i = 2 * start; i < 2 * (start + size); i++) {
      sum += out[i].toDouble() * out[i];
    }
    levels.add(10 * math.log(sum / (2 * size) + 1e-12) / math.ln10);
  }
  final mean = levels.reduce((a, b) => a + b) / levels.length;
  var variance = 0.0;
  for (final l in levels) {
    variance += (l - mean) * (l - mean);
  }
  return math.sqrt(variance / levels.length);
}

bool _allFinite(Float32List buf) {
  for (final x in buf) {
    if (!x.isFinite) return false;
  }
  return true;
}

bool _allZero(Float32List buf) {
  for (final x in buf) {
    if (x != 0.0) return false;
  }
  return true;
}

void _expectIdentical(
  (Float32List, Float32List) a,
  (Float32List, Float32List) b,
) {
  expect(a.$1, orderedEquals(b.$1));
  expect(a.$2, orderedEquals(b.$2));
}

/// Indices `0..n-1` sorted by [key].
List<int> _rank(int n, double Function(int i) key) =>
    List<int>.generate(n, (i) => i)..sort((a, b) => key(a).compareTo(key(b)));

/// Per-spot grain renders of one rate: their summed error against the
/// grain-only render over the first 30 s, the balance of each over 10–60 s,
/// and the draw counts of every render.
final class _SpotRun {
  _SpotRun(this.rate) {
    final whole = _make(rate, solo: _grains);
    final n = whole.spots.count;
    final parts = [
      for (var i = 0; i < n; i++) _make(rate, solo: _grains, spot: i),
    ];
    final energyL = Float64List(n);
    final energyR = Float64List(n);
    final wl = Float32List(kBlockFrames);
    final wr = Float32List(kBlockFrames);
    final sl = Float32List(kBlockFrames);
    final sr = Float32List(kBlockFrames);
    final pl = Float32List(kBlockFrames);
    final pr = Float32List(kBlockFrames);
    final sumBlocks = _blocks(rate, 30);
    final from = _blocks(rate, 10);
    for (var b = 0; b < _blocks(rate, 60); b++) {
      wl.fillRange(0, kBlockFrames, 0.0);
      wr.fillRange(0, kBlockFrames, 0.0);
      sl.fillRange(0, kBlockFrames, 0.0);
      sr.fillRange(0, kBlockFrames, 0.0);
      whole.render(wl, wr, kBlockFrames);
      for (var i = 0; i < n; i++) {
        pl.fillRange(0, kBlockFrames, 0.0);
        pr.fillRange(0, kBlockFrames, 0.0);
        parts[i].render(pl, pr, kBlockFrames);
        for (var k = 0; k < kBlockFrames; k++) {
          sl[k] += pl[k];
          sr[k] += pr[k];
          if (b >= from) {
            energyL[i] += pl[k] * pl[k];
            energyR[i] += pr[k] * pr[k];
          }
        }
      }
      if (b < sumBlocks) {
        for (var k = 0; k < kBlockFrames; k++) {
          sumError = math.max(sumError, (wl[k] - sl[k]).abs());
          sumError = math.max(sumError, (wr[k] - sr[k]).abs());
        }
      }
    }
    spots = whole;
    for (var i = 0; i < n; i++) {
      balances.add((energyR[i] - energyL[i]) / (energyR[i] + energyL[i]));
      for (final layer in _grains) {
        drawsMatch &= parts[i].grainsDrawn(layer) == whole.grainsDrawn(layer);
      }
    }
  }

  final int rate;
  late final StreamSoundscape spots;
  double sumError = 0.0;
  final List<double> balances = [];
  bool drawsMatch = true;
}

final _spotRuns = <int, _SpotRun>{};

_SpotRun _spotRun(int rate) =>
    _spotRuns.putIfAbsent(rate, () => _SpotRun(rate));

/// Draw-count changes of [layer] over 300 s after 1 s of settling.
int _drawn300(int rate, StreamLayer layer, Map<String, double> params) {
  final s = _make(rate, solo: {}, params: params);
  _run(s, _blocks(rate, 1));
  final before = s.grainsDrawn(layer);
  _run(s, _blocks(rate, 300));
  return s.grainsDrawn(layer) - before;
}

/// Plops started over 300 s after 1 s of settling.
int _plops300(int rate, Map<String, double> params) {
  final s = _make(rate, solo: {}, params: params);
  _run(s, _blocks(rate, 1));
  final before = s.plopsStarted;
  _run(s, _blocks(rate, 300));
  return s.plopsStarted - before;
}

/// Block indices of every plop start and every fizz grain over 300 s.
(List<int>, List<int>) _startBlocks(int rate) {
  final s = _make(rate, solo: {});
  final plops = <int>[];
  final fizz = <int>[];
  var p = 0;
  var z = 0;
  _run(s, _blocks(rate, 300), (b) {
    for (; p < s.plopsStarted; p++) {
      plops.add(b);
    }
    for (; z < s.grainsDrawn(StreamLayer.fizz); z++) {
      fizz.add(b);
    }
  });
  return (plops, fizz);
}

void main() {
  for (final rate in _rates) {
    group('$rate Hz', () {
      test('defaults render finite audio at a sane level', () {
        final (l, r) = _render(_make(rate), _blocks(rate, 30));
        expect(_allFinite(l) && _allFinite(r), isTrue);
        expect(
          _rmsStereo(l, r, _at(rate, 5), _at(rate, 30)),
          inInclusiveRange(0.02, 0.3),
        );
      });

      test('render adds into the caller buffers', () {
        final blocks = _blocks(rate, 6);
        final plain = _render(_make(rate), blocks);
        final s = _make(rate);
        final bl = Float32List(kBlockFrames);
        final br = Float32List(kBlockFrames);
        for (var b = 0; b < blocks; b++) {
          bl.fillRange(0, kBlockFrames, 1.0);
          br.fillRange(0, kBlockFrames, 1.0);
          s.render(bl, br, kBlockFrames);
          for (var i = 0; i < kBlockFrames; i++) {
            final k = b * kBlockFrames + i;
            expect(bl[i], closeTo(1.0 + plain.$1[k], 1e-6));
            expect(br[i], closeTo(1.0 + plain.$2[k], 1e-6));
          }
        }
      });

      test('equal seeds render identical samples; another seed differs', () {
        final blocks = _blocks(rate, 20);
        final a = _render(_make(rate), blocks);
        _expectIdentical(a, _render(_make(rate), blocks));
        final c = _render(_make(rate, seed: Rng.mix(1, 101)), blocks);
        expect(c.$1, isNot(orderedEquals(a.$1)));
      });

      test('ignored setParam calls leave the output untouched', () {
        final blocks = _blocks(rate, 6);
        final base = _render(_make(rate), blocks);
        for (final (id, v) in [
          ('flow', double.nan),
          ('nope', 0.9),
          ('flow', 0.5),
        ]) {
          final s = _make(rate)..setParam(id, v);
          _expectIdentical(_render(s, blocks), base);
        }
      });

      test('the layer solos sum to the full render; draws match', () {
        final whole = _make(rate);
        final parts = [
          for (final layer in StreamLayer.values) _make(rate, solo: {layer}),
        ];
        expect(_sumError(whole, parts, _blocks(rate, 30)), lessThan(1e-4));
        for (final p in parts) {
          for (final layer in _grains) {
            expect(p.grainsDrawn(layer), whole.grainsDrawn(layer));
          }
        }
        expect(whole.grainsDrawn(StreamLayer.gurgle), greaterThan(0));
        expect(whole.grainsDrawn(StreamLayer.rush), 0);
      });

      test('the per-spot grain renders sum to the grain render; draws '
          'match', () {
        final run = _spotRun(rate);
        expect(run.spots.spots.count, inInclusiveRange(6, 10));
        expect(run.sumError, lessThan(1e-4));
        expect(run.drawsMatch, isTrue);
      });

      test('each spot is heard at its pan', () {
        final run = _spotRun(rate);
        final spots = run.spots.spots;
        final n = spots.count;
        for (var i = 0; i < n; i++) {
          final pan = spots.pan(i);
          if (pan.abs() < 0.2) continue;
          expect(run.balances[i].sign, pan.sign, reason: 'spot $i');
        }
        expect(_rank(n, (i) => run.balances[i]), _rank(n, spots.pan));
      });

      test('an empty solo is silent from the first block', () {
        final (l, r) = _render(_make(rate, solo: {}), _blocks(rate, 6));
        expect(_allZero(l), isTrue);
        expect(_allZero(r), isTrue);
      });

      test('every layer solo is audible at defaults', () {
        for (final layer in StreamLayer.values) {
          final (l, r) = _render(_make(rate, solo: {layer}), _blocks(rate, 30));
          expect(
            _rmsStereo(l, r, _at(rate, 5), _at(rate, 30)),
            greaterThan(1e-4),
            reason: layer.name,
          );
        }
      });

      for (final flow in [0.0, 0.5, 1.0]) {
        test('gurgle rate at flow $flow', () {
          final n = _drawn300(rate, StreamLayer.gurgle, {'flow': flow});
          final expected = 300 * StreamRecipe.gurgleRate(flow);
          expect(n, closeTo(expected, 0.08 * expected));
        });
      }

      for (final (rock, expected) in [(0.0, 100.0), (1.0, 300.0)]) {
        test('plop rate at rockiness $rock', () {
          final n = _plops300(rate, {'rockiness': rock});
          expect(n, closeTo(expected, 0.15 * expected));
        });
      }

      test('each plop sounds 2 to 4 bubbles within 0.25 s', () {
        final s = _make(rate, solo: {}, params: {'rockiness': 1});
        // A plop's last bubble falls due at most 0.22 s after it, the next
        // plop at least 1/3 s after it: every plop draw from a plop's start
        // block on belongs to that plop.
        final counts = <int>[];
        var startBlock = 0;
        var started = s.plopsStarted;
        var drawn = s.grainsDrawn(StreamLayer.plops);
        _run(s, _blocks(rate, 300), (b) {
          final n = s.plopsStarted;
          if (n > started) {
            expect(n - started, 1);
            counts.add(-1); // the slap
            startBlock = b;
            started = n;
          }
          final d = s.grainsDrawn(StreamLayer.plops);
          if (d > drawn) {
            expect(counts, isNotEmpty);
            expect(
              (b - startBlock) * _block(rate),
              lessThanOrEqualTo(0.25),
              reason: 'block $b',
            );
            counts[counts.length - 1] += d - drawn;
          }
          drawn = d;
        });
        counts.removeLast();
        expect(counts.length, greaterThan(200));
        for (final c in counts) {
          expect(c, inInclusiveRange(2, 4));
        }
        final histogram = {
          for (final c in [2, 3, 4]) c: counts.where((x) => x == c).length,
        };
        print('$rate Hz bubbles per plop: $histogram');
        expect(counts.toSet(), containsAll([2, 4]));
      });

      for (final flow in [0.0, 1.0]) {
        test('fizz rate at flow $flow', () {
          final n = _drawn300(rate, StreamLayer.fizz, {'flow': flow});
          final expected = 300 * StreamRecipe.fizzRate(flow);
          expect(n, closeTo(expected, 0.08 * expected));
        });
      }

      test('size 1 lowers the gurgle and the rush', () {
        double zcr(double size) {
          final (l, _) = _render(
            _make(rate, solo: {StreamLayer.gurgle}, params: {'size': size}),
            _blocks(rate, 60),
          );
          return _zeroCrossingRate(l, _at(rate, 5), _at(rate, 60));
        }

        expect(zcr(1) / zcr(0), inInclusiveRange(0.3, 0.6));
        if (rate != 48000) return;
        double below(double size) =>
            _rushTexture(params: {'size': size}, lowHz: 1000).belowShare;
        expect(below(1), greaterThan(below(0)));
      });

      test('the rush solo at flow 0 is 6 dB under flow 1', () {
        double level(double flow) {
          final (l, r) = _render(
            _make(rate, solo: {StreamLayer.rush}, params: {'flow': flow}),
            _blocks(rate, 60),
          );
          return _rmsStereo(l, r, _at(rate, 5), _at(rate, 60));
        }

        expect(ratioDb(level(1), level(0)), closeTo(6.0, 0.5));
      });

      test('distance 1 is 6 to 14 dB below distance 0', () {
        final blocks = _blocks(rate, 60);
        final near = _render(_make(rate, params: {'distance': 0}), blocks);
        final far = _render(_make(rate, params: {'distance': 1}), blocks);
        final from = _at(rate, 5);
        final to = _at(rate, 60);
        final db = ratioDb(
          _rmsStereo(near.$1, near.$2, from, to),
          _rmsStereo(far.$1, far.$2, from, to),
        );
        expect(db, inInclusiveRange(6, 14));
      });

      for (final (name, params) in [
        ('defaults', const <String, double>{}),
        (
          'every param at 1',
          const {'flow': 1.0, 'size': 1.0, 'rockiness': 1.0, 'distance': 1.0},
        ),
      ]) {
        test('no voice is stolen over 10 minutes at $name', () {
          final s = _make(rate, params: params);
          var most = 0;
          _run(s, _blocks(rate, 600), (_) {
            final v = s.activeVoices;
            expect(v, lessThanOrEqualTo(kMaxVoices));
            if (v > most) most = v;
          });
          print('$rate Hz $name: most $most voices');
          expect(most, greaterThan(0));
          expect(s.stolenVoices, 0);
        });
      }

      test('isQuiet: true when prepared, false while playing, true after '
          'reset, false again one block later', () {
        final s = _make(rate);
        expect(s.isQuiet, isTrue);
        _render(s, _blocks(rate, 6));
        expect(s.isQuiet, isFalse);
        s.reset();
        expect(s.isQuiet, isTrue);
        _render(s, 1);
        expect(s.isQuiet, isFalse);
      });

      test('reset silences voices and audio resumes', () {
        final s = _make(rate);
        _render(s, _blocks(rate, 6));
        expect(s.activeVoices, greaterThan(0));
        s.reset();
        expect(s.activeVoices, 0);
        final (l, r) = _render(s, _blocks(rate, 2));
        expect(_allFinite(l) && _allFinite(r), isTrue);
        expect(_rmsStereo(l, r, 0, l.length), greaterThan(1e-4));
      });
    });
  }

  test('plop and fizz start times agree at 44100 and 48000 Hz over 5 '
      'minutes', () {
    final (pa, fa) = _startBlocks(44100);
    final (pb, fb) = _startBlocks(48000);
    for (final (a, b, what) in [(pa, pb, 'plop'), (fa, fb, 'fizz')]) {
      expect(a.length, b.length, reason: what);
      expect(a.length, greaterThan(100), reason: what);
      for (var i = 0; i < a.length; i++) {
        final ta = a[i] * _block(44100);
        final tb = b[i] * _block(48000);
        expect(
          (ta - tb).abs(),
          lessThanOrEqualTo(_block(44100)),
          reason: '$what $i',
        );
      }
    }
  });

  test('the rush solo leans high at defaults', () {
    final run = renderMaster(
      StreamSoundscape(solo: {StreamLayer.rush}),
      rate: 48000,
      seconds: 70,
    );
    final m = measureTexture(run.out, 48000, run.at(10), run.at(70));
    final std = _frameLevelStdDb(run.out, 48000, run.at(10), run.at(70));
    print(
      'rush solo: above2k ${m.aboveShare.toStringAsFixed(3)} '
      'below500 ${m.belowShare.toStringAsFixed(3)} '
      'frame level std ${std.toStringAsFixed(2)} dB',
    );
    expect(m.aboveShare, greaterThanOrEqualTo(0.25));
    expect(m.belowShare, lessThanOrEqualTo(0.17));
  });

  test("each spot's level spreads at most 2 LU", () {
    final n = _make(48000).spots.count;
    final spreads = <String, double>{};
    for (final (name, params) in [
      ('defaults', const <String, double>{}),
      ('rockiness 1', const {'rockiness': 1.0}),
    ]) {
      for (var i = 0; i < n; i++) {
        final spread = measureSpot(
          // Plops join once task 14 trims plopGain (PLAN amendment).
          StreamSoundscape(
            solo: {StreamLayer.gurgle, StreamLayer.fizz},
            spot: i,
          ),
          48000,
          params: params,
        ).spread;
        print('$name spot $i: spread ${spread.toStringAsFixed(2)} LU');
        spreads['$name spot $i'] = spread;
      }
    }
    spreads.forEach((what, spread) {
      expect(spread, lessThanOrEqualTo(2.0), reason: what);
    });
  });
}
