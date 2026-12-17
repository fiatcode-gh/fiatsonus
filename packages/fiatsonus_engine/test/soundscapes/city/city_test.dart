import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fiatsonus_engine/src/core/engine_constants.dart';
import 'package:fiatsonus_engine/src/primitives/biquad.dart';
import 'package:fiatsonus_engine/src/primitives/noise_table.dart';
import 'package:fiatsonus_engine/src/primitives/rng.dart';
import 'package:fiatsonus_engine/src/soundscapes/city/city_recipe.dart';
import 'package:fiatsonus_engine/src/soundscapes/city/city_roads.dart';
import 'package:fiatsonus_engine/src/soundscapes/city/city_soundscape.dart';
import 'package:test/test.dart';

import '../../checks/soundscape_checks.dart';
import '../../support/signals.dart';

const _rate = 48000;

/// The seed `Master(seed: 1)` gives its first slot.
final _seed = Rng.mix(1, 100);

/// Master seed of the solo-sum render: with Traffic 1 its first 60 s hold
/// an air-brake hiss.
const _hissMasterSeed = 1;

final _banks = <int, NoiseBank>{};

NoiseBank _bank(int rate) =>
    _banks.putIfAbsent(rate, () => NoiseBank(rate, Rng.mix(1, 1)));

CitySoundscape _make({
  int rate = _rate,
  Set<CityLayer>? solo,
  int? road,
  int? seed,
  Map<String, double> params = const {},
}) {
  final s = CitySoundscape(solo: solo, road: road)
    ..prepare(rate, seed ?? _seed, _bank(rate));
  params.forEach(s.setParam);
  return s;
}

/// Whole blocks covering [seconds] at [rate].
int _blocks(double seconds, [int rate = _rate]) =>
    (seconds * rate / kBlockFrames).ceil();

/// Renders [blocks] full blocks into fresh zeroed buffers and returns them
/// joined.
(Float32List, Float32List) _render(CitySoundscape s, int blocks) {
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

/// Renders [blocks] blocks into one scratch pair, calling [after] with the
/// block index and the block's samples after each block.
void _run(
  CitySoundscape s,
  int blocks, [
  void Function(int block, Float32List left, Float32List right)? after,
]) {
  final bl = Float32List(kBlockFrames);
  final br = Float32List(kBlockFrames);
  for (var b = 0; b < blocks; b++) {
    bl.fillRange(0, kBlockFrames, 0.0);
    br.fillRange(0, kBlockFrames, 0.0);
    s.render(bl, br, kBlockFrames);
    after?.call(b, bl, br);
  }
}

/// Renders [whole] and every scape in [parts] in lockstep for [blocks]
/// blocks and returns the largest per-sample distance between the sum of the
/// parts and the whole, over the whole's peak.
double _sumError(CitySoundscape whole, List<CitySoundscape> parts, int blocks) {
  final wl = Float32List(kBlockFrames);
  final wr = Float32List(kBlockFrames);
  final pl = Float32List(kBlockFrames);
  final pr = Float32List(kBlockFrames);
  var worst = 0.0;
  var peak = 0.0;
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
      peak = math.max(peak, math.max(wl[i].abs(), wr[i].abs()));
      worst = math.max(worst, (wl[i] - pl[i]).abs());
      worst = math.max(worst, (wr[i] - pr[i]).abs());
    }
  }
  expect(peak, greaterThan(0.0));
  return worst / peak;
}

double _rmsStereo(Float32List l, Float32List r, int from, int to) {
  final a = rms(Float32List.sublistView(l, from, to));
  final b = rms(Float32List.sublistView(r, from, to));
  return math.sqrt((a * a + b * b) / 2);
}

bool _silent(Float32List buf, [int from = 0, int? to]) {
  for (var i = from; i < (to ?? buf.length); i++) {
    if (buf[i] != 0.0) return false;
  }
  return true;
}

/// Event counts of a render: started, started per type, dropped.
List<int> _counts(CitySoundscape s) => [
  s.vehiclesStarted,
  for (final t in CityVehicleType.values) s.vehiclesStartedOf(t),
  s.vehiclesDropped,
];

/// Share of the energy of the left channel of [out] over [from]..[to] frames
/// that passes two cascaded RBJ high-passes (Q 0.7071) at [hz].
double _highShare(Int16List out, int rate, int from, int to, double hz) {
  final x = Float32List(to - from);
  var total = 0.0;
  for (var i = 0; i < x.length; i++) {
    final v = out[(from + i) * 2] / 32768.0;
    x[i] = v;
    total += v * v;
  }
  for (var k = 0; k < 2; k++) {
    (Biquad()
          ..prepare(rate)
          ..set(BiquadType.highPass, hz, 0.7071))
        .processMono(x, 0, x.length);
  }
  var high = 0.0;
  for (final v in x) {
    high += v * v;
  }
  return high / total;
}

void main() {
  group('identity', () {
    test('id and params', () {
      final s = CitySoundscape();
      expect(s.id, 'city');
      expect(s.params, CityRecipe.params);
    });

    test('roads are the roads of salt 1 of the prepared seed', () {
      final s = _make();
      final expected = CityRoads(Rng.mix(_seed, 1));
      expect(s.roads.count, expected.count);
      for (var r = 0; r < expected.count; r++) {
        expect(s.roads.metres(r), expected.metres(r));
        expect(s.roads.angle(r), expected.angle(r));
      }
    });
  });

  group('determinism', () {
    test('two renders of 30 s with seed 1 are identical; seed 2 differs', () {
      final blocks = _blocks(30);
      final a = _render(_make(), blocks);
      final b = _render(_make(), blocks);
      expect(a.$1, orderedEquals(b.$1));
      expect(a.$2, orderedEquals(b.$2));
      final c = _render(_make(seed: Rng.mix(2, 100)), blocks);
      expect(c.$1, isNot(orderedEquals(a.$1)));
    });

    test('chunks of 64 and 1024 frames give the same samples', () {
      final a = renderMaster(
        CitySoundscape(),
        rate: _rate,
        seconds: 30,
        chunk: 64,
      );
      final b = renderMaster(
        CitySoundscape(),
        rate: _rate,
        seconds: 30,
        chunk: 1024,
      );
      expect(a.out, orderedEquals(b.out));
    });
  });

  group('solos', () {
    test('the five layer solos sum to the mix (60 s, Traffic 1, master seed '
        '$_hissMasterSeed)', () {
      final seed = Rng.mix(_hissMasterSeed, 100);
      const params = {'traffic': 1.0};
      final blocks = _blocks(60);
      final (hl, hr) = _render(
        _make(seed: seed, solo: {CityLayer.hiss}, params: params),
        blocks,
      );
      expect(_silent(hl) && _silent(hr), isFalse, reason: 'no hiss');
      final error = _sumError(_make(seed: seed, params: params), [
        for (final layer in CityLayer.values)
          _make(seed: seed, solo: {layer}, params: params),
      ], blocks);
      expect(error, lessThanOrEqualTo(1e-3));
    });

    test('road solos of the pass-bys sum to all roads (60 s, Traffic 1)', () {
      const solo = {CityLayer.tires, CityLayer.engines, CityLayer.hiss};
      const params = {'traffic': 1.0};
      final count = _make().roads.count;
      final error = _sumError(_make(solo: solo, params: params), [
        for (var r = 0; r < count; r++)
          _make(solo: solo, road: r, params: params),
      ], _blocks(60));
      expect(error, lessThanOrEqualTo(1e-3));
    });

    test('the timeline does not depend on what is heard (600 s)', () {
      List<int> counts(Set<CityLayer>? solo, {int? road}) {
        final s = _make(solo: solo, road: road);
        _run(s, _blocks(600));
        return _counts(s);
      }

      final full = counts(null);
      expect(full[0], greaterThan(0));
      expect(counts({CityLayer.rumble}), full);
      expect(counts({CityLayer.tires}, road: 0), full);
      expect(counts({CityLayer.hiss}), full);
    });

    test('rumble and hum sound in every 1 s window of 60 s', () {
      for (final layer in [CityLayer.rumble, CityLayer.hum]) {
        final (l, r) = _render(_make(solo: {layer}), _blocks(60));
        for (var w = 0; w < 60; w++) {
          expect(
            _rmsStereo(l, r, w * _rate, (w + 1) * _rate),
            greaterThan(1e-4),
            reason: '$layer, window $w',
          );
        }
      }
    });
  });

  group('traffic and time', () {
    int started(Map<String, double> params, double seconds) {
      final s = _make(params: params);
      _run(s, _blocks(seconds));
      return s.vehiclesStarted;
    }

    test('pass-bys in 600 s at Traffic 0, 0.4 and 1', () {
      expect(started({'traffic': 0}, 600), inInclusiveRange(14, 26));
      expect(started({'traffic': 0.4}, 600), inInclusiveRange(44, 74));
      expect(started({'traffic': 1}, 600), inInclusiveRange(240, 360));
    });

    test('Time 0 has 2.2 to 4 times the pass-bys of Time 1', () {
      final early = started({'time': 0}, 600);
      final late = started({'time': 1}, 600);
      expect(early / late, inInclusiveRange(2.2, 4.0));
    });

    test('late: more motorbikes than cars; early: more cars; buses in both '
        '(1800 s, Traffic 1)', () {
      CitySoundscape run(double time) {
        final s = _make(params: {'traffic': 1, 'time': time});
        _run(s, _blocks(1800));
        return s;
      }

      int of(CitySoundscape s, CityVehicleType t) => s.vehiclesStartedOf(t);
      final late = run(1);
      expect(
        of(late, CityVehicleType.motorbike),
        greaterThan(of(late, CityVehicleType.car)),
      );
      expect(of(late, CityVehicleType.bus), greaterThan(0));
      final early = run(0);
      expect(
        of(early, CityVehicleType.car),
        greaterThan(of(early, CityVehicleType.motorbike)),
      );
      expect(of(early, CityVehicleType.bus), greaterThan(0));
    });
  });

  group('slots and voices', () {
    for (final rate in const [44100, 48000]) {
      test('$rate Hz: 600 s at Traffic 1, Time 0 drops no pass-by and uses '
          'at most ${CityRecipe.vehicleSlots} slots', () {
        final s = _make(rate: rate, params: {'traffic': 1, 'time': 0});
        var most = 0;
        _run(s, _blocks(600, rate), (_, _, _) {
          final n = s.activeVehicles;
          expect(n, lessThanOrEqualTo(CityRecipe.vehicleSlots));
          if (n > most) most = n;
        });
        expect(s.vehiclesDropped, 0);
        expect(most, greaterThan(2));
        printOnFailure('largest activeVehicles: $most');
      });
    }

    test('activeVoices is the vehicles plus the hiss voices, at most 20 '
        '(600 s, Traffic 1)', () {
      final s = _make(params: {'traffic': 1});
      var hissSeen = false;
      _run(s, _blocks(600), (_, _, _) {
        final hiss = s.activeVoices - s.activeVehicles;
        expect(hiss, inInclusiveRange(0, CityRecipe.hissVoices));
        expect(s.activeVoices, lessThanOrEqualTo(20));
        if (hiss > 0) hissSeen = true;
      });
      expect(hissSeen, isTrue);
    });

    test('hiss solo: silent before the first bus, sounds later, no voice '
        'stolen (600 s, Traffic 1)', () {
      final s = _make(solo: {CityLayer.hiss}, params: {'traffic': 1});
      // Buses started before the current block.
      var buses = 0;
      var sounded = false;
      _run(s, _blocks(600), (b, l, r) {
        final silent = _silent(l) && _silent(r);
        if (buses == 0) {
          expect(silent, isTrue, reason: 'block $b sounds before any bus');
        }
        if (!silent) sounded = true;
        buses = s.vehiclesStartedOf(CityVehicleType.bus);
      });
      expect(buses, greaterThan(0));
      expect(sounded, isTrue);
      expect(s.stolenVoices, 0);
    });

    test('reset mid-render: quiet, no vehicle, then finite audio', () {
      final s = _make(params: {'traffic': 1});
      _run(s, _blocks(30));
      expect(s.activeVehicles, greaterThan(0));
      s.reset();
      expect(s.isQuiet, isTrue);
      expect(s.activeVehicles, 0);
      var bad = 0;
      _run(s, _blocks(10), (_, l, r) {
        for (var i = 0; i < kBlockFrames; i++) {
          if (!l[i].isFinite || !r[i].isFinite) bad++;
        }
      });
      expect(bad, 0);
    });
  });

  group('distance', () {
    test('Distance 1 loses at least 6 dB of the share above 2 kHz and stays '
        'within 3 LU of Distance 0 (600 s)', () {
      final near = renderMaster(
        CitySoundscape(),
        rate: _rate,
        seconds: 600,
        params: {'distance': 0},
      );
      final far = renderMaster(
        CitySoundscape(),
        rate: _rate,
        seconds: 600,
        params: {'distance': 1},
      );
      final from = near.at(10);
      final to = near.at(600);
      final nearShare = _highShare(near.out, _rate, from, to, 2000);
      final farShare = _highShare(far.out, _rate, from, to, 2000);
      expect(10 * math.log(nearShare / farShare) / math.ln10, greaterThan(6));
      expect((near.lufs(10, 600) - far.lufs(10, 600)).abs(), lessThan(3));
    });
  });

  group('finite', () {
    for (final (name, params) in [
      ('defaults', const <String, double>{}),
      for (final corner in paramCorners(CityRecipe.params))
        ('corner $corner', corner),
    ]) {
      test('600 s at $name', () {
        final s = _make(params: params);
        var bad = 0;
        _run(s, _blocks(600), (_, l, r) {
          for (var i = 0; i < kBlockFrames; i++) {
            if (!l[i].isFinite || !r[i].isFinite) bad++;
          }
        });
        expect(bad, 0);
      });
    }
  });
}
