import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fiatsonus_engine/src/core/engine_constants.dart';
import 'package:fiatsonus_engine/src/primitives/noise_table.dart';
import 'package:fiatsonus_engine/src/primitives/rng.dart';
import 'package:fiatsonus_engine/src/soundscapes/forest/forest_recipe.dart';
import 'package:fiatsonus_engine/src/soundscapes/forest/forest_soundscape.dart';
import 'package:test/test.dart';

import '../../support/signals.dart';

const _rates = [44100, 48000];

const _all0 = {'insects': 0.0, 'warmth': 0.0, 'wind': 0.0};
const _all1 = {'insects': 1.0, 'warmth': 1.0, 'wind': 1.0};

final _seed = Rng.mix(1, 100);
final _banks = <int, NoiseBank>{};

NoiseBank _bank(int rate) =>
    _banks.putIfAbsent(rate, () => NoiseBank(rate, Rng.mix(1, 1)));

ForestSoundscape _make(
  int rate, {
  Set<ForestLayer>? solo,
  int? cricket,
  int? katydid,
  int? seed,
  Map<String, double> params = const {},
}) {
  final s = ForestSoundscape(solo: solo, cricket: cricket, katydid: katydid)
    ..prepare(rate, seed ?? _seed, _bank(rate));
  params.forEach(s.setParam);
  return s;
}

/// Whole blocks covering [seconds] at [rate].
int _blocks(int rate, double seconds) => (seconds * rate / kBlockFrames).ceil();

/// Sample index of [seconds] at [rate].
int _at(int rate, double seconds) => (seconds * rate).round();

/// Renders [blocks] full blocks into fresh zeroed buffers and returns them
/// joined.
(Float32List, Float32List) _render(ForestSoundscape s, int blocks) {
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
void _run(ForestSoundscape s, int blocks, [void Function(int block)? after]) {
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
  ForestSoundscape whole,
  List<ForestSoundscape> parts,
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

bool _allFinite(Float32List buf) {
  for (final x in buf) {
    if (!x.isFinite) return false;
  }
  return true;
}

bool _silent(Float32List buf, [int from = 0, int? to]) {
  for (var i = from; i < (to ?? buf.length); i++) {
    if (buf[i] != 0.0) return false;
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

/// Whether the solo of one individual sounds over 4..120 s.
bool _sounds(
  int rate,
  Map<String, double> params, {
  int? cricket,
  int? katydid,
}) {
  final (l, r) = _render(
    _make(
      rate,
      solo: {cricket != null ? ForestLayer.crickets : ForestLayer.katydids},
      cricket: cricket,
      katydid: katydid,
      params: params,
    ),
    _blocks(rate, 120),
  );
  final from = _at(rate, 4);
  final to = _at(rate, 120);
  return !_silent(l, from, to) || !_silent(r, from, to);
}

/// Sounds that start after at least [gapSeconds] of exact zeros in [x] over
/// `[from, to)`.
int _onsets(Float32List x, int rate, int from, int to, double gapSeconds) {
  final gap = _at(rate, gapSeconds);
  var zeros = 0;
  var n = 0;
  for (var i = from; i < to; i++) {
    if (x[i] == 0.0) {
      zeros++;
    } else {
      if (zeros >= gap) n++;
      zeros = 0;
    }
  }
  return n;
}

void main() {
  test('id, params and an ignored unknown param', () {
    final s = ForestSoundscape();
    expect(s.id, 'forest');
    expect(s.params, ForestRecipe.params);
    for (final rate in _rates) {
      final blocks = _blocks(rate, 6);
      final base = _render(_make(rate), blocks);
      final s = _make(rate)..setParam('nope', 0.9);
      _expectIdentical(_render(s, blocks), base);
    }
  });

  for (final rate in _rates) {
    group('$rate Hz', () {
      for (final (name, params) in [
        ('defaults', const <String, double>{}),
        ('every param at 0', _all0),
        ('every param at 1', _all1),
      ]) {
        test('renders finite audible audio at $name', () {
          final (l, r) = _render(
            _make(rate, params: params),
            _blocks(rate, 30),
          );
          expect(_allFinite(l) && _allFinite(r), isTrue);
          expect(
            _rmsStereo(l, r, _at(rate, 4), _at(rate, 30)),
            greaterThan(1e-4),
          );
        });
      }

      for (final (name, params) in [
        ('defaults', const <String, double>{}),
        ('every param at 1', _all1),
      ]) {
        test('the layer solos sum to the mix at $name', () {
          final whole = _make(rate, params: params);
          final parts = [
            for (final layer in ForestLayer.values)
              _make(rate, solo: {layer}, params: params),
          ];
          expect(_sumError(whole, parts, _blocks(rate, 20)), lessThan(1e-6));
        });
      }

      test('the individual crickets sum to the crickets solo', () {
        const params = {'insects': 1.0};
        final whole = _make(rate, solo: {ForestLayer.crickets}, params: params);
        final parts = [
          for (var i = 0; i < ForestRecipe.cricketSlots; i++)
            _make(
              rate,
              solo: {ForestLayer.crickets},
              cricket: i,
              params: params,
            ),
        ];
        expect(_sumError(whole, parts, _blocks(rate, 20)), lessThan(1e-6));
      });

      test('the individual katydids sum to the katydids solo', () {
        const params = {'insects': 1.0};
        final whole = _make(rate, solo: {ForestLayer.katydids}, params: params);
        final parts = [
          for (var j = 0; j < ForestRecipe.katydidSlots; j++)
            _make(
              rate,
              solo: {ForestLayer.katydids},
              katydid: j,
              params: params,
            ),
        ];
        expect(_sumError(whole, parts, _blocks(rate, 20)), lessThan(1e-6));
      });

      test("a cricket's timeline does not depend on Insects", () {
        final blocks = _blocks(rate, 60);
        (Float32List, Float32List) first(double insects) => _render(
          _make(
            rate,
            solo: {ForestLayer.crickets},
            cricket: 0,
            params: {'insects': insects},
          ),
          blocks,
        );
        final low = first(0);
        expect(_silent(low.$1), isFalse);
        _expectIdentical(low, first(1));

        (Float32List, Float32List) last(double insects) => _render(
          _make(
            rate,
            solo: {ForestLayer.crickets},
            cricket: 11,
            params: {'insects': insects},
          ),
          blocks,
        );
        final half = last(0.5);
        expect(_silent(half.$1) && _silent(half.$2), isTrue);
        expect(_silent(last(1).$1), isFalse);
      });

      for (final (insects, crickets, katydids) in [
        (0.0, 3, 0),
        (0.5, 8, 2),
        (1.0, 12, 4),
      ]) {
        test('Insects $insects sounds $crickets crickets and $katydids '
            'katydids', () {
          final params = {'insects': insects};
          var c = 0;
          for (var i = 0; i < ForestRecipe.cricketSlots; i++) {
            if (_sounds(rate, params, cricket: i)) c++;
          }
          var k = 0;
          for (var j = 0; j < ForestRecipe.katydidSlots; j++) {
            if (_sounds(rate, params, katydid: j)) k++;
          }
          expect(c, crickets);
          expect(k, katydids);
        });
      }

      test('Warmth 1 chirps 2.5 times as often as Warmth 0; katydids '
          'ignore it', () {
        int chirps(double warmth) {
          final (l, _) = _render(
            _make(
              rate,
              solo: {ForestLayer.crickets},
              cricket: 0,
              params: {'warmth': warmth},
            ),
            _blocks(rate, 120),
          );
          return _onsets(l, rate, _at(rate, 4), _at(rate, 120), 0.05);
        }

        final cold = chirps(0);
        final warm = chirps(1);
        expect(cold, greaterThan(50));
        expect(warm / cold, closeTo(2.5, 0.5));

        final blocks = _blocks(rate, 60);
        (Float32List, Float32List) katydids(double warmth) => _render(
          _make(rate, solo: {ForestLayer.katydids}, params: {'warmth': warmth}),
          blocks,
        );
        final a = katydids(0);
        expect(_silent(a.$1), isFalse);
        _expectIdentical(a, katydids(1));
      });

      test('Wind: leaves silent at 0 and 3.33 times louder at 1 than at '
          '0.3', () {
        (Float32List, Float32List) solo(
          ForestLayer layer,
          double wind,
          double s,
        ) => _render(
          _make(rate, solo: {layer}, params: {'wind': wind}),
          _blocks(rate, s),
        );

        final still = solo(ForestLayer.leaves, 0, 30);
        expect(_silent(still.$1, _at(rate, 4)), isTrue);
        expect(_silent(still.$2, _at(rate, 4)), isTrue);

        final from = _at(rate, 4);
        final to = _at(rate, 120);
        final calm = solo(ForestLayer.leaves, 0.3, 120);
        final windy = solo(ForestLayer.leaves, 1, 120);
        final ratio =
            _rmsStereo(windy.$1, windy.$2, from, to) /
            _rmsStereo(calm.$1, calm.$2, from, to);
        expect(ratio, closeTo(1 / 0.3, 0.35 / 0.3));
      });

      test('Wind: rustle only above 0.5; air ignores it', () {
        final calm = _render(
          _make(rate, solo: {ForestLayer.rustle}, params: {'wind': 0.3}),
          _blocks(rate, 60),
        );
        expect(_silent(calm.$1) && _silent(calm.$2), isTrue);
        final windy = _render(
          _make(rate, solo: {ForestLayer.rustle}, params: {'wind': 1}),
          _blocks(rate, 60),
        );
        expect(_silent(windy.$1), isFalse);

        final blocks = _blocks(rate, 30);
        (Float32List, Float32List) air(double wind) => _render(
          _make(rate, solo: {ForestLayer.air}, params: {'wind': wind}),
          blocks,
        );
        _expectIdentical(air(0), air(1));
      });

      test('stepping Insects never clicks an onset or an end', () {
        final s = _make(
          rate,
          solo: {ForestLayer.crickets, ForestLayer.katydids},
        );
        final half = _blocks(rate, 0.5);
        final total = _blocks(rate, 60);
        final left = Float32List(total * kBlockFrames);
        final right = Float32List(total * kBlockFrames);
        final bl = Float32List(kBlockFrames);
        final br = Float32List(kBlockFrames);
        for (var b = 0; b < total; b++) {
          if (b % half == 0) s.setParam('insects', (b ~/ half).isEven ? 0 : 1);
          bl.fillRange(0, kBlockFrames, 0.0);
          br.fillRange(0, kBlockFrames, 0.0);
          s.render(bl, br, kBlockFrames);
          left.setAll(b * kBlockFrames, bl);
          right.setAll(b * kBlockFrames, br);
        }
        const limit = 1e-3 * ForestRecipe.cricketGain;
        final gap = _at(rate, 0.002);
        for (final x in [left, right]) {
          var zeros = 0;
          var runs = 0;
          for (var i = 0; i < x.length; i++) {
            if (x[i] == 0.0) {
              zeros++;
              continue;
            }
            if (zeros >= gap && i > zeros) {
              runs++;
              expect(x[i].abs(), lessThan(limit), reason: 'onset at $i');
              expect(
                x[i - zeros - 1].abs(),
                lessThan(limit),
                reason: 'end at ${i - zeros - 1}',
              );
            }
            zeros = 0;
          }
          expect(runs, greaterThan(100));
        }
      });

      for (final (name, params) in [
        ('defaults', const <String, double>{}),
        ('every param at 1', _all1),
      ]) {
        test('voices stay within the limit over 10 minutes at $name', () {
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

      test('reset silences every voice and audio resumes', () {
        final s = _make(rate, params: _all1);
        final limit = _blocks(rate, 10);
        var b = 0;
        for (; b < limit && s.activeVoices == 0; b++) {
          _run(s, 1);
        }
        expect(s.activeVoices, greaterThan(0));
        s.reset();
        expect(s.activeVoices, 0);
        final (l, r) = _render(s, _blocks(rate, 2));
        expect(_allFinite(l) && _allFinite(r), isTrue);
        expect(_rmsStereo(l, r, 0, l.length), greaterThan(1e-4));
      });

      test('has no DC offset', () {
        final (l, r) = _render(_make(rate), _blocks(rate, 30));
        for (final x in [l, r]) {
          var sum = 0.0;
          for (final v in x) {
            sum += v;
          }
          expect((sum / x.length).abs(), lessThan(1e-4));
        }
      });

      test('equal seeds render identical samples; another seed differs', () {
        final blocks = _blocks(rate, 20);
        final a = _render(_make(rate), blocks);
        _expectIdentical(a, _render(_make(rate), blocks));
        final c = _render(_make(rate, seed: Rng.mix(1, 101)), blocks);
        expect(c.$1, isNot(orderedEquals(a.$1)));
      });
    });
  }
}
