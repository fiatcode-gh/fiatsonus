import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fiatsonus_engine/src/core/engine_constants.dart';
import 'package:fiatsonus_engine/src/primitives/biquad.dart';
import 'package:fiatsonus_engine/src/primitives/noise_table.dart';
import 'package:fiatsonus_engine/src/primitives/rng.dart';
import 'package:fiatsonus_engine/src/soundscapes/ocean/ocean.dart';
import 'package:fiatsonus_engine/src/soundscapes/ocean/ocean_recipe.dart';
import 'package:test/test.dart';

import '../../checks/soundscape_checks.dart';
import '../../support/signals.dart';

const _rates = [44100, 48000];

final _seed = Rng.mix(1, 100);
final _banks = <int, NoiseBank>{};

NoiseBank _bank(int rate) =>
    _banks.putIfAbsent(rate, () => NoiseBank(rate, Rng.mix(1, 1)));

Ocean _make(
  int rate, {
  Set<OceanLayer>? solo,
  int? seed,
  Map<String, double> params = const {},
}) {
  final o = Ocean(solo: solo)..prepare(rate, seed ?? _seed, _bank(rate));
  params.forEach(o.setParam);
  return o;
}

/// Whole blocks covering [seconds] at [rate].
int _blocks(int rate, double seconds) => (seconds * rate / kBlockFrames).ceil();

/// Sample index of [seconds] at [rate].
int _at(int rate, double seconds) => (seconds * rate).round();

/// Seconds of one block at [rate].
double _block(int rate) => kBlockFrames / rate;

/// Renders [blocks] full blocks into fresh zeroed buffers and returns them
/// joined. [before] runs ahead of each block with its index.
(Float32List, Float32List) _render(
  Ocean o,
  int blocks, {
  void Function(int block)? before,
}) {
  final left = Float32List(blocks * kBlockFrames);
  final right = Float32List(blocks * kBlockFrames);
  final bl = Float32List(kBlockFrames);
  final br = Float32List(kBlockFrames);
  for (var b = 0; b < blocks; b++) {
    before?.call(b);
    bl.fillRange(0, kBlockFrames, 0.0);
    br.fillRange(0, kBlockFrames, 0.0);
    o.render(bl, br, kBlockFrames);
    left.setAll(b * kBlockFrames, bl);
    right.setAll(b * kBlockFrames, br);
  }
  return (left, right);
}

/// Renders [blocks] blocks into one scratch pair (output discarded) and
/// returns the index of every block in which a wave started.
List<int> _startBlocks(Ocean o, int blocks, {void Function()? after}) {
  final bl = Float32List(kBlockFrames);
  final br = Float32List(kBlockFrames);
  final starts = <int>[];
  var count = o.wavesStarted;
  for (var b = 0; b < blocks; b++) {
    o.render(bl, br, kBlockFrames);
    final n = o.wavesStarted;
    for (var k = count; k < n; k++) {
      starts.add(b);
    }
    count = n;
    after?.call();
  }
  return starts;
}

double _rmsStereo(Float32List l, Float32List r, int from, int to) {
  final a = rms(Float32List.sublistView(l, from, to));
  final b = rms(Float32List.sublistView(r, from, to));
  return math.sqrt((a * a + b * b) / 2);
}

/// Share of the energy of [left] from 5 s on that passes two cascaded RBJ
/// biquads (Q 0.7071) of [type] at [hz].
double _bandShare(Float32List left, int rate, BiquadType type, double hz) {
  final x = Float32List.fromList(left.sublist(_at(rate, 5)));
  var total = 0.0;
  for (final v in x) {
    total += v * v;
  }
  for (var k = 0; k < 2; k++) {
    (Biquad()
          ..prepare(rate)
          ..set(type, hz, 0.7071))
        .processMono(x, 0, x.length);
  }
  var band = 0.0;
  for (final v in x) {
    band += v * v;
  }
  return band / total;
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
        final o = _make(rate);
        final bl = Float32List(kBlockFrames);
        final br = Float32List(kBlockFrames);
        for (var b = 0; b < blocks; b++) {
          bl.fillRange(0, kBlockFrames, 1.0);
          br.fillRange(0, kBlockFrames, 1.0);
          o.render(bl, br, kBlockFrames);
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
          ('size', double.nan),
          ('nope', 0.9),
          ('size', 0.5),
        ]) {
          final o = _make(rate)..setParam(id, v);
          _expectIdentical(_render(o, blocks), base);
        }
      });

      test('the first wave starts 0.5 to 3 s (scaled) after prepare', () {
        final starts = _startBlocks(_make(rate, solo: {}), _blocks(rate, 5));
        expect(starts, isNotEmpty);
        final scale = OceanRecipe.gapScale(0.5);
        final at = starts.first * _block(rate);
        expect(at, lessThanOrEqualTo(3.0 * scale));
        expect(at + _block(rate), greaterThanOrEqualTo(0.5 * scale));
      });

      for (final rhythm in [0.0, 0.5, 1.0]) {
        test('gaps over 30 minutes at rhythm $rhythm stay in range and '
            'vary', () {
          final o = _make(rate, solo: {}, params: {'rhythm': rhythm});
          var most = 0;
          final starts = _startBlocks(
            o,
            _blocks(rate, 1800),
            after: () {
              final n = o.activeWaves;
              expect(n, lessThanOrEqualTo(OceanRecipe.maxWaves));
              if (n > most) most = n;
            },
          );
          final scale = OceanRecipe.gapScale(rhythm);
          final block = _block(rate);
          final gaps = <double>[];
          for (var i = 1; i < starts.length; i++) {
            gaps.add((starts[i] - starts[i - 1]) * block);
          }
          expect(gaps.length, greaterThan(100));
          for (final g in gaps) {
            expect(g, greaterThanOrEqualTo(6.0 * scale - block));
            expect(g, lessThanOrEqualTo(17.5 * scale + block));
          }
          final mean = gaps.reduce((a, b) => a + b) / gaps.length;
          var v = 0.0;
          for (final g in gaps) {
            v += (g - mean) * (g - mean);
          }
          final cv = math.sqrt(v / gaps.length) / mean;
          expect(cv, greaterThanOrEqualTo(0.2));
          if (rhythm == 1.0) expect(most, greaterThan(1));
        });
      }
    });
  }

  test('wave start times agree at 44100 and 48000 Hz over 5 minutes', () {
    final a = _startBlocks(_make(44100, solo: {}), _blocks(44100, 300));
    final b = _startBlocks(_make(48000, solo: {}), _blocks(48000, 300));
    expect(a.length, b.length);
    expect(a.length, greaterThan(20));
    for (var i = 0; i < a.length; i++) {
      final ta = a[i] * _block(44100);
      final tb = b[i] * _block(48000);
      expect((ta - tb).abs(), lessThanOrEqualTo(_block(44100)), reason: '$i');
    }
  });

  for (final rate in _rates) {
    group('$rate Hz', () {
      test('waves solo at size 1 is 9 to 15 dB above size 0', () {
        double lufs(double size) => renderMaster(
          Ocean(solo: {OceanLayer.waves}),
          rate: rate,
          seconds: 120,
          params: {'size': size},
        ).lufs(0, 120);
        expect(lufs(1) - lufs(0), inInclusiveRange(9, 15));
      });

      test('distance 1 is 8 to 25 dB below distance 0', () {
        final blocks = _blocks(rate, 60);
        final near = _render(_make(rate, params: {'distance': 0}), blocks);
        final far = _render(_make(rate, params: {'distance': 1}), blocks);
        final from = _at(rate, 5);
        final to = _at(rate, 60);
        final db = ratioDb(
          _rmsStereo(near.$1, near.$2, from, to),
          _rmsStereo(far.$1, far.$2, from, to),
        );
        expect(db, inInclusiveRange(8, 25));
      });

      test('isQuiet: true when prepared, false while playing, true after '
          'reset, false again one block later', () {
        final o = _make(rate);
        expect(o.isQuiet, isTrue);
        _render(o, _blocks(rate, 6));
        expect(o.isQuiet, isFalse);
        expect(o.activeWaves, greaterThan(0));
        o.reset();
        expect(o.isQuiet, isTrue);
        _render(o, 1);
        expect(o.isQuiet, isFalse);
      });

      test('reset silences voices and audio resumes', () {
        final o = _make(rate);
        _render(o, _blocks(rate, 6));
        expect(o.activeVoices, greaterThan(0));
        o.reset();
        expect(o.activeVoices, 0);
        expect(o.activeWaves, 0);
        final (l, r) = _render(o, _blocks(rate, 2));
        expect(_allFinite(l) && _allFinite(r), isTrue);
        expect(_rmsStereo(l, r, 0, l.length), greaterThan(1e-4));
      });

      test('an empty solo is silent from the first block', () {
        final (l, r) = _render(_make(rate, solo: {}), _blocks(rate, 6));
        expect(_allZero(l), isTrue);
        expect(_allZero(r), isTrue);
      });

      test('swell and waves solos are audible at defaults', () {
        for (final layer in [OceanLayer.swell, OceanLayer.waves]) {
          final o = _make(rate, solo: {layer});
          final (l, r) = _render(o, _blocks(rate, 15));
          expect(
            _rmsStereo(l, r, _at(rate, 3), _at(rate, 15)),
            greaterThan(1e-3),
            reason: layer.name,
          );
          expect(o.blocksRendered(layer), greaterThan(0), reason: layer.name);
        }
      });

      test('foam grains sound only around washes', () {
        final o = _make(rate);
        // A grain may outlive the wash by its own length.
        final longest = math.max(
          OceanRecipe.bubbleMaxSeconds,
          OceanRecipe.pebbleMaxSeconds,
        );
        final quiet = (longest * rate / kBlockFrames).ceil() + 1;
        final bl = Float32List(kBlockFrames);
        final br = Float32List(kBlockFrames);
        var calm = 0;
        var checked = 0;
        var most = 0;
        for (var b = 0; b < _blocks(rate, 120); b++) {
          o.render(bl, br, kBlockFrames);
          calm = o.washDrive == 0.0 ? calm + 1 : 0;
          final grains = o.activeVoices - o.activeWaves;
          if (grains > most) most = grains;
          if (calm >= quiet) {
            expect(grains, 0, reason: 'block $b');
            checked++;
          }
        }
        expect(checked, greaterThan(100));
        expect(most, greaterThan(0));
      });

      test(
        'far surf is audible alone at every slider\'s ends',
        () {
          final ids = [for (final s in OceanRecipe.params) s.id];
          for (final p in [
            <String, double>{},
            {for (final id in ids) id: 0.0},
            {for (final id in ids) id: 1.0},
          ]) {
            final run = renderMaster(
              Ocean(solo: {OceanLayer.farSurf}),
              rate: rate,
              seconds: 30,
              params: p,
            );
            expect(run.lufs(5, 30), greaterThanOrEqualTo(-60), reason: '$p');
          }
          final o = _make(rate, solo: {OceanLayer.farSurf});
          _render(o, _blocks(rate, 2));
          expect(o.blocksRendered(OceanLayer.farSurf), greaterThan(0));
        },
        skip: OceanRecipe.farSurfGain == 0.0 ? 'farSurfGain is neutral' : false,
      );

      test(
        'isQuiet covers the far surf band',
        () {
          final o = _make(rate, solo: {OceanLayer.farSurf});
          _render(o, _blocks(rate, 6));
          expect(o.isQuiet, isFalse);
          o.reset();
          expect(o.isQuiet, isTrue);
        },
        skip: OceanRecipe.farSurfGain == 0.0 ? 'farSurfGain is neutral' : false,
      );

      test('foam bubbles sit below 2 kHz', () {
        final o = _make(rate, solo: {OceanLayer.foam}, params: {'distance': 0});
        final (l, _) = _render(o, _blocks(rate, 60));
        final low = _bandShare(l, rate, BiquadType.lowPass, 2000);
        final high = _bandShare(l, rate, BiquadType.highPass, 4000);
        expect(low, greaterThan(4 * high), reason: 'low $low, high $high');
      });

      test('wind sits low, not in the hiss band', () {
        final o = _make(rate, solo: {OceanLayer.wind}, params: {'distance': 0});
        final (l, _) = _render(o, _blocks(rate, 60));
        final low = _bandShare(l, rate, BiquadType.lowPass, 1200);
        final high = _bandShare(l, rate, BiquadType.highPass, 2000);
        expect(low, greaterThan(high), reason: 'low $low, high $high');
      });

      test('pebbles sit below the glass band', () {
        final o = _make(
          rate,
          solo: {OceanLayer.pebble},
          params: {'beach': 1, 'distance': 0},
        );
        final (l, _) = _render(o, _blocks(rate, 60));
        final low = _bandShare(l, rate, BiquadType.lowPass, 2500);
        final high = _bandShare(l, rate, BiquadType.highPass, 4000);
        expect(low, greaterThan(2 * high), reason: 'low $low, high $high');
      });

      test('foam solo is audible at defaults', () {
        final o = _make(rate, solo: {OceanLayer.foam});
        final (l, r) = _render(o, _blocks(rate, 30));
        expect(
          _rmsStereo(l, r, _at(rate, 3), _at(rate, 30)),
          greaterThan(1e-4),
        );
        expect(o.blocksRendered(OceanLayer.foam), greaterThan(0));
      });

      test('beach 0 renders no pebbles; beach 1 pebble solo is audible', () {
        final off = _make(rate, solo: {OceanLayer.pebble});
        final (l0, r0) = _render(off, _blocks(rate, 5));
        expect(_allZero(l0) && _allZero(r0), isTrue);
        expect(off.blocksRendered(OceanLayer.pebble), 0);
        final on = _make(rate, solo: {OceanLayer.pebble}, params: {'beach': 1});
        final (l1, r1) = _render(on, _blocks(rate, 30));
        expect(
          _rmsStereo(l1, r1, _at(rate, 3), _at(rate, 30)),
          greaterThan(1e-4),
        );
        expect(on.blocksRendered(OceanLayer.pebble), greaterThan(0));
      });

      test('wind 0 stops processing the wind and silences its solo', () {
        final o = _make(rate, solo: {OceanLayer.wind}, params: {'wind': 0});
        _render(o, _blocks(rate, 5));
        final count = o.blocksRendered(OceanLayer.wind);
        final (l, r) = _render(o, _blocks(rate, 15));
        expect(o.blocksRendered(OceanLayer.wind), count);
        final from = _at(rate, 10);
        expect(_allZero(Float32List.sublistView(l, from)), isTrue);
        expect(_allZero(Float32List.sublistView(r, from)), isTrue);
      });

      test('wind solo at 1 is 11 to 17 dB above wind 0.2', () {
        double lufs(double wind) => renderMaster(
          Ocean(solo: {OceanLayer.wind}),
          rate: rate,
          seconds: 60,
          params: {'wind': wind},
        ).lufs(0, 60);
        expect(lufs(1) - lufs(0.2), inInclusiveRange(11, 17));
      });

      test('foam fades at least 12 dB faster than the waves with '
          'distance', () {
        final blocks = _blocks(rate, 60);
        final from = _at(rate, 5);
        final to = _at(rate, 60);
        double fade(OceanLayer layer) {
          final near = _render(
            _make(rate, solo: {layer}, params: {'distance': 0}),
            blocks,
          );
          final far = _render(
            _make(rate, solo: {layer}, params: {'distance': 1}),
            blocks,
          );
          return ratioDb(
            _rmsStereo(near.$1, near.$2, from, to),
            _rmsStereo(far.$1, far.$2, from, to),
          );
        }

        expect(
          fade(OceanLayer.foam) - fade(OceanLayer.waves),
          greaterThanOrEqualTo(12),
        );
      });

      test('a short block writes only its frames', () {
        final o = _make(rate);
        final l = Float32List(kBlockFrames);
        final r = Float32List(kBlockFrames);
        // 100-frame blocks: past the latest first wave (3 s × gapScale).
        for (var b = 0; b < 2000; b++) {
          l.fillRange(0, kBlockFrames, 2.0);
          r.fillRange(0, kBlockFrames, 2.0);
          o.render(l, r, 100);
          for (var i = 100; i < kBlockFrames; i++) {
            expect(l[i], 2.0);
            expect(r[i], 2.0);
          }
        }
        expect(o.wavesStarted, greaterThan(0));
        expect(l.sublist(0, 100).any((x) => x != 2.0), isTrue);
      });

      test('wild param values every block stay finite', () {
        const values = [-5.0, 0.0, 0.5, 1.0, 6.0, double.nan];
        final ids = [for (final p in OceanRecipe.params) p.id];
        final o = _make(rate);
        final (l, r) = _render(
          o,
          _blocks(rate, 30),
          before: (b) {
            for (var k = 0; k < ids.length; k++) {
              o.setParam(ids[k], values[(b + k) % values.length]);
            }
          },
        );
        expect(_allFinite(l) && _allFinite(r), isTrue);
        expect(o.wavesStarted, greaterThan(0));
      });
    });
  }

  test('wave start blocks stay those of the recipe before the sound pass', () {
    expect(
      _startBlocks(_make(48000, solo: {}), _blocks(48000, 300)).take(20),
      orderedEquals([
        451, 1970, 4386, 6560, 8361, 9933, 11665, 13846, 15009, 18089, //
        20666, 23255, 24810, 27008, 28870, 31427, 33916, 35532, 37752, 40744,
      ]),
    );
  });

  test('spilling waves are about spillShare of all waves over 30 '
      'minutes', () {
    final o = _make(48000, solo: {});
    _startBlocks(o, _blocks(48000, 1800));
    expect(o.wavesStarted, greaterThan(100));
    expect(
      o.spillsStarted / o.wavesStarted,
      closeTo(OceanRecipe.spillShare, 0.1),
    );
    if (OceanRecipe.spillShare == 0.0) expect(o.spillsStarted, 0);
  });

  test('pebble drive stays in 0..1 and only runs while the foam drive '
      'does', () {
    final o = _make(48000, params: {'size': 1, 'rhythm': 1, 'beach': 1});
    final bl = Float32List(kBlockFrames);
    final br = Float32List(kBlockFrames);
    for (var b = 0; b < _blocks(48000, 120); b++) {
      o.render(bl, br, kBlockFrames);
      final p = o.pebbleDrive;
      expect(p, inInclusiveRange(0.0, 1.0), reason: 'block $b');
      if (p > 0.0) expect(o.washDrive, greaterThan(0.0), reason: 'block $b');
    }
  });

  test('solo stems sum to the full render', () {
    final blocks = _blocks(48000, 30);
    const params = {'beach': 1.0};
    final full = _render(_make(48000, params: params), blocks);
    final sumL = Float64List(full.$1.length);
    final sumR = Float64List(full.$2.length);
    for (final layer in OceanLayer.values) {
      final (l, r) = _render(
        _make(48000, solo: {layer}, params: params),
        blocks,
      );
      for (var i = 0; i < l.length; i++) {
        sumL[i] += l[i];
        sumR[i] += r[i];
      }
    }
    var worst = 0.0;
    for (var i = 0; i < sumL.length; i++) {
      final dl = (sumL[i] - full.$1[i]).abs();
      final dr = (sumR[i] - full.$2[i]).abs();
      if (dl > worst) worst = dl;
      if (dr > worst) worst = dr;
    }
    expect(worst, lessThanOrEqualTo(1e-4));
  });

  test('voices stay within the budget over 10 minutes at full busyness', () {
    final o = _make(
      48000,
      params: {'size': 1, 'rhythm': 1, 'beach': 1, 'wind': 1},
    );
    final bl = Float32List(kBlockFrames);
    final br = Float32List(kBlockFrames);
    var most = 0;
    for (var b = 0; b < _blocks(48000, 600); b++) {
      o.render(bl, br, kBlockFrames);
      final v = o.activeVoices;
      expect(v, lessThanOrEqualTo(kMaxVoices));
      if (v > most) most = v;
    }
    expect(most, greaterThan(OceanRecipe.maxWaves));
    expect(o.stolenVoices, 0);
  });
}
