import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fiatsonus_engine/src/core/engine_constants.dart';
import 'package:fiatsonus_engine/src/primitives/grain_cloud.dart';
import 'package:fiatsonus_engine/src/primitives/noise_table.dart';
import 'package:fiatsonus_engine/src/primitives/rng.dart';
import 'package:fiatsonus_engine/src/primitives/smoother.dart';
import 'package:fiatsonus_engine/src/soundscapes/waterfall/waterfall.dart';
import 'package:fiatsonus_engine/src/soundscapes/waterfall/waterfall_recipe.dart';
import 'package:test/test.dart';

import '../../support/signals.dart';
import '../../support/waterfall_layers.dart';

const _rates = [44100, 48000];

final _seed = Rng.mix(1, 100);
final _banks = <int, NoiseBank>{};

NoiseBank _bank(int rate) =>
    _banks.putIfAbsent(rate, () => NoiseBank(rate, Rng.mix(1, 1)));

Waterfall _make(
  int rate, {
  Set<WaterfallLayer>? solo,
  int? seed,
  Map<String, double> params = const {},
}) {
  final w = Waterfall(solo: solo)..prepare(rate, seed ?? _seed, _bank(rate));
  params.forEach(w.setParam);
  return w;
}

/// Whole blocks covering [seconds] at [rate].
int _blocks(int rate, double seconds) => (seconds * rate / kBlockFrames).ceil();

/// Sample index of [seconds] at [rate].
int _at(int rate, double seconds) => (seconds * rate).round();

/// Renders [blocks] full blocks into fresh zeroed buffers and returns them
/// joined. [before] runs ahead of each block and [after] after it, with its
/// index.
(Float32List, Float32List) _render(
  Waterfall w,
  int blocks, {
  void Function(int block)? before,
  void Function(int block)? after,
}) {
  final left = Float32List(blocks * kBlockFrames);
  final right = Float32List(blocks * kBlockFrames);
  final bl = Float32List(kBlockFrames);
  final br = Float32List(kBlockFrames);
  for (var b = 0; b < blocks; b++) {
    before?.call(b);
    bl.fillRange(0, kBlockFrames, 0.0);
    br.fillRange(0, kBlockFrames, 0.0);
    w.render(bl, br, kBlockFrames);
    after?.call(b);
    left.setAll(b * kBlockFrames, bl);
    right.setAll(b * kBlockFrames, br);
  }
  return (left, right);
}

double _rmsRange(Float32List buf, int from, int to) =>
    rms(Float32List.sublistView(buf, from, to));

double _rmsStereo(Float32List l, Float32List r, int from, int to) {
  final a = _rmsRange(l, from, to);
  final b = _rmsRange(r, from, to);
  return math.sqrt((a * a + b * b) / 2);
}

bool _allFinite(Float32List buf) {
  for (final x in buf) {
    if (!x.isFinite) return false;
  }
  return true;
}

bool _allZeroFrom(Float32List buf, int from) {
  for (var i = from; i < buf.length; i++) {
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

/// The PLAN 4.6 smoothing proof for one param step. Returns the ratio of the
/// first 64 frames' maximum difference to the following second's.
double _stepRatio(
  int rate,
  String id,
  double value, {
  Set<WaterfallLayer>? solo,
}) {
  final pre = _blocks(rate, 2.0);
  final total = pre + _blocks(rate, 1.0) + 1;
  final a = _render(_make(rate, solo: solo), total);
  final bw = _make(rate, solo: solo);
  final b = _render(
    bw,
    total,
    before: (blk) {
      if (blk == pre) bw.setParam(id, value);
    },
  );
  final step = pre * kBlockFrames;
  double diff(int i) {
    final l = (b.$1[i] - a.$1[i]).abs();
    final r = (b.$2[i] - a.$2[i]).abs();
    return l > r ? l : r;
  }

  for (var i = 0; i < step; i++) {
    expect(diff(i), 0.0, reason: 'before the step at $i');
  }
  var early = 0.0;
  for (var i = step; i < step + 64; i++) {
    final d = diff(i);
    if (d > early) early = d;
  }
  var later = 0.0;
  for (var i = step + 64; i < step + 64 + rate; i++) {
    final d = diff(i);
    if (d > later) later = d;
  }
  expect(later, greaterThan(1e-3), reason: '$id -> $value moves the output');
  expect(early, lessThanOrEqualTo(0.1 * later), reason: '$id -> $value');
  return early / later;
}

/// M3: p95 - p5 of the 100 ms stereo power levels (dB) of a 60 s render of
/// [layer]'s solo at 48 kHz, from 2 s on.
double _movementDb(WaterfallLayer layer) {
  const rate = 48000;
  const window = 4800;
  final levels = <double>[];
  var acc = 0.0;
  var n = 0;
  final (l, r) = _render(_make(rate, solo: {layer}), _blocks(rate, 60));
  for (var i = 0; i < l.length; i++) {
    acc += l[i] * l[i] + r[i] * r[i];
    if (++n == window) {
      levels.add(10 * math.log(acc / n + 1e-20) / math.ln10);
      acc = 0.0;
      n = 0;
    }
  }
  final sorted = levels.sublist(_at(rate, 2) ~/ window)..sort();
  return sorted[(0.95 * sorted.length).floor()] -
      sorted[(0.05 * sorted.length).floor()];
}

/// M5: sample variance / mean of per-4,800-frame start counts, from 2 s on.
/// [renderBlock] renders one block and returns the starts counted so far.
double _dispersion(int Function() renderBlock) {
  const rate = 48000;
  const window = 4800;
  final counts = <int>[];
  var frames = 0;
  var last = 0;
  for (var b = 0; b < _blocks(rate, 62); b++) {
    final total = renderBlock();
    frames += kBlockFrames;
    if (frames >= window) {
      frames -= window;
      counts.add(total - last);
      last = total;
    }
  }
  final c = counts.sublist(_at(rate, 2) ~/ window);
  final mean = c.reduce((a, b) => a + b) / c.length;
  var sum = 0.0;
  for (final x in c) {
    sum += (x - mean) * (x - mean);
  }
  return sum / (c.length - 1) / mean;
}

void main() {
  test(
    'the motion moves',
    () {
      final motion = _movementDb(WaterfallLayer.motion);
      final roar = _movementDb(WaterfallLayer.roar);
      print(
        'M3 motion ${motion.toStringAsFixed(2)} dB, '
        'roar ${roar.toStringAsFixed(2)} dB',
      );
      expect(motion, greaterThanOrEqualTo(3.0));
      expect(roar, lessThanOrEqualTo(1.5));
    },
    skip: soundingWaterfallLayers().contains(WaterfallLayer.motion)
        ? null
        : 'motion off (gain 0)',
  );

  test('the texture rate clumps', () {
    final w = _make(48000, solo: {WaterfallLayer.texture});
    final bl = Float32List(kBlockFrames);
    final br = Float32List(kBlockFrames);
    final texture = _dispersion(() {
      w.render(bl, br, kBlockFrames);
      return w.textureGrains;
    });
    final cloud = GrainCloud(Rng(Rng.mix(1, 4)))
      ..prepare(48000)
      ..rate = 250;
    var starts = 0;
    final constant = _dispersion(() {
      while (cloud.nextStart(kBlockFrames) >= 0) {
        starts++;
      }
      return starts;
    });
    print(
      'M5 texture ${texture.toStringAsFixed(2)}, '
      'constant rate ${constant.toStringAsFixed(2)}',
    );
    expect(texture, greaterThanOrEqualTo(1.25));
    expect(constant, lessThan(1.25));
  }, skip: WaterfallRecipe.clumpDepth > 0 ? null : 'clumps off (depth 0)');

  for (final rate in _rates) {
    group('$rate Hz', () {
      for (final (layer, low, high) in [
        (WaterfallLayer.pool, 2.5, 5.0),
        (WaterfallLayer.weight, 9.0, 12.0),
      ]) {
        test(
          'the ${layer.name} grows with Height',
          () {
            final blocks = _blocks(rate, 25);
            final level = <double>[
              for (final h in [0.0, 1.0])
                () {
                  final (l, r) = _render(
                    _make(rate, solo: {layer}, params: {'height': h}),
                    blocks,
                  );
                  return _rmsStereo(l, r, _at(rate, 5), _at(rate, 25));
                }(),
            ];
            final db = ratioDb(level[1], level[0]);
            print(
              '${layer.name} Height growth $rate Hz: '
              '${db.toStringAsFixed(2)} dB',
            );
            expect(db, inInclusiveRange(low, high));
          },
          skip: soundingWaterfallLayers().contains(layer)
              ? null
              : '${layer.name} off (gain 0)',
        );
      }

      test('defaults render finite audio at a sane level', () {
        final (l, r) = _render(_make(rate), _blocks(rate, 10));
        expect(_allFinite(l) && _allFinite(r), isTrue);
        final from = _at(rate, 5);
        final to = _at(rate, 10);
        for (final ch in [l, r]) {
          expect(_rmsRange(ch, from, to), inInclusiveRange(0.03, 0.15));
        }
      });

      test('render adds into the caller buffers', () {
        final blocks = _blocks(rate, 2);
        final plain = _render(_make(rate), blocks);
        final w = _make(rate);
        final bl = Float32List(kBlockFrames);
        final br = Float32List(kBlockFrames);
        for (var b = 0; b < blocks; b++) {
          bl.fillRange(0, kBlockFrames, 1.0);
          br.fillRange(0, kBlockFrames, 1.0);
          w.render(bl, br, kBlockFrames);
          for (var i = 0; i < kBlockFrames; i++) {
            final k = b * kBlockFrames + i;
            expect(bl[i], closeTo(1.0 + plain.$1[k], 1e-6));
            expect(br[i], closeTo(1.0 + plain.$2[k], 1e-6));
          }
        }
      });

      test('equal seeds render identical samples; another seed differs', () {
        final blocks = _blocks(rate, 10);
        final a = _render(_make(rate), blocks);
        _expectIdentical(a, _render(_make(rate), blocks));
        final c = _render(_make(rate, seed: Rng.mix(1, 101)), blocks);
        expect(c.$1, isNot(orderedEquals(a.$1)));
      });

      test('ignored setParam calls leave the output untouched', () {
        final blocks = _blocks(rate, 3);
        final base = _render(_make(rate), blocks);
        for (final (id, v) in [
          ('height', double.nan),
          ('nope', 0.9),
          ('height', 0.5),
        ]) {
          final w = _make(rate)..setParam(id, v);
          _expectIdentical(_render(w, blocks), base);
        }
      });

      test('setParam clamps to 0..1', () {
        final blocks = _blocks(rate, 3);
        _expectIdentical(
          _render(_make(rate, params: {'height': 7}), blocks),
          _render(_make(rate, params: {'height': 1}), blocks),
        );
      });

      test('param steps are smoothed', () {
        _stepRatio(rate, 'spray', 1);
        _stepRatio(rate, 'width', 0);
        _stepRatio(rate, 'distance', 1);
        _stepRatio(rate, 'distance', 0);
        _stepRatio(
          rate,
          'height',
          1,
          solo: {
            WaterfallLayer.roar,
            WaterfallLayer.body,
            WaterfallLayer.spray,
            WaterfallLayer.weight,
          },
        );
      });

      test('width 0 is exact mono', () {
        final (l, r) = _render(
          _make(rate, params: {'width': 0}),
          _blocks(rate, 10),
        );
        final from = _at(rate, 5);
        for (var i = from; i < l.length; i++) {
          expect(l[i], r[i], reason: 'frame $i');
        }
      });

      test('width 1 keeps the channels decorrelated', () {
        final (l, r) = _render(
          _make(rate, params: {'width': 1}),
          _blocks(rate, 12),
        );
        var lr = 0.0;
        var ll = 0.0;
        var rr = 0.0;
        for (var i = _at(rate, 2); i < _at(rate, 12); i++) {
          lr += l[i] * r[i];
          ll += l[i] * l[i];
          rr += r[i] * r[i];
        }
        expect((lr / math.sqrt(ll * rr)).abs(), lessThan(0.3));
      });

      test('distance 1 is 8 to 25 dB below distance 0', () {
        final blocks = _blocks(rate, 15);
        final near = _render(_make(rate, params: {'distance': 0}), blocks);
        final far = _render(_make(rate, params: {'distance': 1}), blocks);
        final from = _at(rate, 5);
        final to = _at(rate, 15);
        final db = ratioDb(
          _rmsStereo(near.$1, near.$2, from, to),
          _rmsStereo(far.$1, far.$2, from, to),
        );
        expect(db, inInclusiveRange(8, 25));
      });

      test('body at height 1 is 5 to 12 dB above height 0', () {
        final blocks = _blocks(rate, 10);
        const body = {WaterfallLayer.body};
        final low = _render(
          _make(rate, solo: body, params: {'height': 0}),
          blocks,
        );
        final high = _render(
          _make(rate, solo: body, params: {'height': 1}),
          blocks,
        );
        final from = _at(rate, 3);
        final to = _at(rate, 10);
        final db = ratioDb(
          _rmsStereo(high.$1, high.$2, from, to),
          _rmsStereo(low.$1, low.$2, from, to),
        );
        expect(db, inInclusiveRange(5, 12));
      });

      test('spray 0 silences the spray solo and stops processing it', () {
        final w = _make(
          rate,
          solo: {WaterfallLayer.spray},
          params: {'spray': 0},
        );
        final at3 = _blocks(rate, 3);
        _render(w, at3);
        final count = w.blocksRendered(WaterfallLayer.spray);
        final (l, r) = _render(w, _blocks(rate, 17));
        expect(w.blocksRendered(WaterfallLayer.spray), count);
        final from = _at(rate, 12);
        expect(_allZeroFrom(l, from), isTrue);
        expect(_allZeroFrom(r, from), isTrue);
      });

      test('spray 0.4 processes the spray layer every block', () {
        final w = _make(rate, solo: {WaterfallLayer.spray});
        final blocks = _blocks(rate, 3);
        _render(
          w,
          blocks,
          before: (b) => expect(w.blocksRendered(WaterfallLayer.spray), b),
        );
        expect(w.blocksRendered(WaterfallLayer.spray), blocks);
      });

      test('coefficients update only while height or distance moves', () {
        final w = _make(rate);
        _render(w, _blocks(rate, 3));
        final still = w.coefficientUpdates;
        _render(w, 500);
        expect(w.coefficientUpdates, still);

        w
          ..setParam('spray', 1)
          ..setParam('width', 0);
        _render(w, _blocks(rate, 1));
        expect(w.coefficientUpdates, still);

        w.setParam('height', 1);
        _render(w, 10);
        final afterHeight = w.coefficientUpdates;
        expect(afterHeight, greaterThan(still));

        _render(w, _blocks(rate, 4));
        final settled = w.coefficientUpdates;
        w.setParam('distance', 1);
        _render(w, 10);
        expect(w.coefficientUpdates, greaterThan(settled));
      });

      test('an empty solo is silent from the first block', () {
        final (l, r) = _render(_make(rate, solo: {}), _blocks(rate, 2));
        expect(_allZeroFrom(l, 0), isTrue);
        expect(_allZeroFrom(r, 0), isTrue);
      });

      test('every single-layer solo is audible at defaults', () {
        for (final layer in soundingWaterfallLayers()) {
          final (l, r) = _render(_make(rate, solo: {layer}), _blocks(rate, 3));
          expect(
            _rmsStereo(l, r, _at(rate, 1), _at(rate, 3)),
            greaterThan(1e-3),
            reason: layer.name,
          );
        }
      });

      test('a layer at gain 0 renders nothing and claims no voice', () {
        final sounding = soundingWaterfallLayers();
        for (final layer in WaterfallLayer.values) {
          if (sounding.contains(layer)) continue;
          final w = _make(rate, solo: {layer});
          final (l, r) = _render(
            w,
            _blocks(rate, 10),
            after: (b) =>
                expect(w.activeVoices, 0, reason: '${layer.name} block $b'),
          );
          expect(_allZeroFrom(l, 0), isTrue, reason: layer.name);
          expect(_allZeroFrom(r, 0), isTrue, reason: layer.name);
          expect(w.blocksRendered(layer), 0, reason: layer.name);
        }
      });

      test('a solo claims no voice it does not render', () {
        final w = _make(
          rate,
          solo: {WaterfallLayer.roar},
          params: {'height': 1},
        );
        _render(
          w,
          _blocks(rate, 20),
          after: (b) => expect(w.activeVoices, 0, reason: 'block $b'),
        );
      });

      test('solo renders sum to the full render', () {
        final blocks = _blocks(rate, 20);
        for (final params in const <Map<String, double>>[
          {},
          {'height': 1, 'distance': 0},
        ]) {
          final (fullL, fullR) = _render(_make(rate, params: params), blocks);
          final sumL = Float64List(fullL.length);
          final sumR = Float64List(fullR.length);
          for (final layer in WaterfallLayer.values) {
            final (l, r) = _render(
              _make(rate, solo: {layer}, params: params),
              blocks,
            );
            for (var i = 0; i < l.length; i++) {
              sumL[i] += l[i];
              sumR[i] += r[i];
            }
          }
          var worst = 0.0;
          for (var i = 0; i < fullL.length; i++) {
            worst = math.max(worst, (fullL[i] - sumL[i]).abs());
            worst = math.max(worst, (fullR[i] - sumR[i]).abs());
          }
          expect(worst, lessThanOrEqualTo(1e-5), reason: '$params');
        }
      });

      test('reset silences voices and audio resumes', () {
        final w = _make(rate);
        _render(w, _blocks(rate, 2));
        w.reset();
        expect(w.activeVoices, 0);
        final (l, r) = _render(w, _blocks(rate, 2));
        expect(_allFinite(l) && _allFinite(r), isTrue);
        expect(_rmsStereo(l, r, 0, l.length), greaterThan(1e-3));
      });

      test('isQuiet: true when prepared, false while playing, true after '
          'reset', () {
        final w = _make(rate);
        expect(w.isQuiet, isTrue);
        _render(w, _blocks(rate, 2));
        expect(w.isQuiet, isFalse);
        expect(w.activeVoices, greaterThan(0));
        w.reset();
        expect(w.isQuiet, isTrue);
      });

      test('reset silences a ringing spray tail in the next block', () {
        final w = _make(rate, solo: {WaterfallLayer.spray});
        _render(w, _blocks(rate, 2));
        w.setParam('spray', 0);
        final limit = _blocks(rate, 5);
        Float32List? tailL;
        Float32List? tailR;
        for (var b = 0; b < limit; b++) {
          final before = w.blocksRendered(WaterfallLayer.spray);
          final (l, r) = _render(w, 1);
          if (w.blocksRendered(WaterfallLayer.spray) == before) {
            tailL = l;
            tailR = r;
            break;
          }
        }
        expect(tailL, isNotNull, reason: 'spray still processed after 5 s');
        expect(
          tailL!.any((x) => x != 0.0) || tailR!.any((x) => x != 0.0),
          isTrue,
        );
        w.reset();
        final (l, r) = _render(w, 1);
        expect(l, everyElement(0.0));
        expect(r, everyElement(0.0));
        expect(w.isQuiet, isTrue);
      });

      test('a width step ramps linearly inside its first block', () {
        final a = _make(rate);
        final b = _make(rate);
        _render(a, _blocks(rate, 2));
        _render(b, _blocks(rate, 2));
        b.setParam('width', 0);
        final (aL, aR) = _render(a, 1);
        final (bL, bR) = _render(b, 1);
        final w1 =
            (Smoother(0.7)
                  ..prepare(rate, const Duration(milliseconds: 200))
                  ..target = 0)
                .next();
        final dw = w1 - 0.7;
        var total = 0.0;
        for (var i = 0; i < kBlockFrames; i++) {
          final e = (aL[i] - aR[i]) * (dw / 1.4) * (i + 1) / kBlockFrames;
          total += e.abs();
          expect(((bL[i] - aL[i]) - e).abs(), lessThan(1e-6), reason: 'L $i');
          expect(((bR[i] - aR[i]) + e).abs(), lessThan(1e-6), reason: 'R $i');
        }
        expect(total, greaterThan(0.01));
      });

      test('a short block writes only its frames', () {
        final w = _make(rate);
        final l = Float32List(kBlockFrames);
        final r = Float32List(kBlockFrames);
        for (var b = 0; b < 20; b++) {
          l.fillRange(0, kBlockFrames, 2.0);
          r.fillRange(0, kBlockFrames, 2.0);
          w.render(l, r, 100);
          for (var i = 100; i < kBlockFrames; i++) {
            expect(l[i], 2.0);
            expect(r[i], 2.0);
          }
        }
        expect(l.sublist(0, 100).any((x) => x != 2.0), isTrue);
      });

      test('wild param values every block stay finite', () {
        const values = [-5.0, 0.0, 0.5, 1.0, 6.0, double.nan];
        const ids = ['height', 'spray', 'width', 'distance'];
        final w = _make(rate);
        final (l, r) = _render(
          w,
          _blocks(rate, 5),
          before: (b) {
            for (var k = 0; k < ids.length; k++) {
              w.setParam(ids[k], values[(b + k) % values.length]);
            }
          },
        );
        expect(_allFinite(l) && _allFinite(r), isTrue);
      });
    });
  }

  test('no voice is stolen over 600 s at any corner', () {
    const ids = ['height', 'spray', 'width', 'distance'];
    final corners = <(int, Map<String, double>)>[
      for (var bits = 0; bits < 16; bits++)
        (
          48000,
          {
            for (var k = 0; k < ids.length; k++)
              ids[k]: (bits >> k) & 1 == 1 ? 1.0 : 0.0,
          },
        ),
      (44100, {'height': 1, 'spray': 0, 'width': 0, 'distance': 0}),
    ];
    for (final (rate, params) in corners) {
      final w = _make(rate, params: params);
      var most = 0;
      var firstSteal = -1;
      final bl = Float32List(kBlockFrames);
      final br = Float32List(kBlockFrames);
      final blocks = _blocks(rate, 600);
      for (var b = 0; b < blocks; b++) {
        bl.fillRange(0, kBlockFrames, 0.0);
        br.fillRange(0, kBlockFrames, 0.0);
        w.render(bl, br, kBlockFrames);
        final n = w.activeVoices;
        if (n > most) most = n;
        if (firstSteal < 0 && w.stolenVoices != 0) firstSteal = b;
      }
      print('M4 $rate Hz $params: most $most');
      expect(firstSteal, -1, reason: '$rate Hz $params: first steal block');
      expect(most, inInclusiveRange(1, kMaxVoices), reason: '$rate Hz $params');
    }
  }, timeout: const Timeout(Duration(minutes: 10)));
}
