import 'dart:typed_data';

import 'package:fiatsonus_engine/src/core/engine_constants.dart';
import 'package:fiatsonus_engine/src/primitives/biquad.dart';
import 'package:fiatsonus_engine/src/primitives/modulator.dart';
import 'package:fiatsonus_engine/src/primitives/noise_table.dart';
import 'package:fiatsonus_engine/src/primitives/rng.dart';
import 'package:fiatsonus_engine/src/soundscapes/common/flutter_band.dart';
import 'package:test/test.dart';

const _rate = 48000;
const _tableFrames = 997;

NoiseTable _table() {
  final rng = Rng(9);
  final l = Float32List(_tableFrames), r = Float32List(_tableFrames);
  for (var i = 0; i < _tableFrames; i++) {
    l[i] = rng.nextDouble() * 2 - 1;
    r[i] = rng.nextDouble() * 2 - 1;
  }
  return NoiseTable.fromChannels(l, r);
}

Rng _bandRng() => Rng(Rng.mix(1, 2));

/// A band prepared as the brief's fixture: walks 0.3–2 Hz and 4–12 Hz,
/// band 1 kHz at Q 2.
FlutterBand _band(NoiseTable table) =>
    FlutterBand(slowMinHz: 0.3, slowMaxHz: 2, fastMinHz: 4, fastMaxHz: 12)
      ..prepare(_rate, _bandRng(), table)
      ..setBand(1000, 2);

/// The band's draws replayed from an equal-seeded generator.
final class _Twin {
  final int pos0;
  final Modulator slow;
  final Modulator fast;

  _Twin._(this.pos0, this.slow, this.fast);

  /// Draws in the band's order: position, slow walk, fast walk.
  factory _Twin() {
    final rng = _bandRng();
    final pos0 = rng.nextU32() % _tableFrames;
    final slow = Modulator(rng, minHz: 0.3, maxHz: 2)..prepare(_rate);
    final fast = Modulator(rng, minHz: 4, maxHz: 12)..prepare(_rate);
    return _Twin._(pos0, slow, fast);
  }
}

final class _Buses {
  final tempL = Float32List(kBlockFrames);
  final tempR = Float32List(kBlockFrames);
  final busL = Float32List(kBlockFrames);
  final busR = Float32List(kBlockFrames);

  void render(FlutterBand band, double level, double slow, double fast) =>
      band.render(tempL, tempR, busL, busR, kBlockFrames, level, slow, fast);
}

void main() {
  group('silence', () {
    for (final level in [0.0, double.nan, -1.0]) {
      test('level $level adds nothing and leaves the filter quiet', () {
        final band = _band(_table());
        final b = _Buses();
        b.busL.fillRange(0, kBlockFrames, 0.25);
        b.busR.fillRange(0, kBlockFrames, 0.25);
        final before = Float32List.fromList(b.busL);
        for (var k = 0; k < 50; k++) {
          b.render(band, level, 1, 1);
        }
        expect(b.busL, before);
        expect(b.busR, before);
        expect(band.isQuiet, isTrue);
        expect(band.gain, 0.0);
      });
    }
  });

  test('at depth 0 renders the table through the band at the level', () {
    final table = _table();
    final band = _band(table);
    final twin = _Twin();
    var refPos = twin.pos0;
    final bp = Biquad()
      ..prepare(_rate)
      ..set(BiquadType.bandPass, 1000, 2);
    final rL = Float32List(kBlockFrames), rR = Float32List(kBlockFrames);
    final b = _Buses();
    for (var k = 0; k < 20; k++) {
      b.busL.fillRange(0, kBlockFrames, 0);
      b.busR.fillRange(0, kBlockFrames, 0);
      b.render(band, 0.5, 0, 0);
      refPos = table.read(rL, rR, refPos, kBlockFrames, 1.0);
      bp.processStereo(rL, rR, kBlockFrames);
      for (var i = 0; i < kBlockFrames; i++) {
        expect(b.busL[i], closeTo(rL[i] * 0.5, 1e-6), reason: 'L $k/$i');
        expect(b.busR[i], closeTo(rR[i] * 0.5, 1e-6), reason: 'R $k/$i');
      }
    }
  });

  group('gain', () {
    test('is the fast walk on the slow walk on the level', () {
      final band = _band(_table());
      final twin = _Twin();
      final b = _Buses();
      for (var k = 0; k < 2000; k++) {
        b.render(band, 0.8, 0.6, 0.3);
        twin.slow.next();
        twin.fast.next();
        final want = twin.fast.modulate(twin.slow.modulate(0.8, 0.6), 0.3);
        expect(band.gain, equals(want), reason: 'block $k');
      }
    });

    test('stays within 0..4 × level at full depth', () {
      final band = _band(_table());
      final b = _Buses();
      for (var k = 0; k < 2000; k++) {
        b.render(band, 0.8, 1, 1);
        expect(band.gain.isFinite, isTrue);
        expect(band.gain, inInclusiveRange(0.0, 4 * 0.8));
      }
    });

    test('walks continue through silence', () {
      final table = _table();
      final a = _band(table), bb = _band(table);
      final ba = _Buses(), bbuf = _Buses();
      for (var k = 1; k <= 200; k++) {
        ba.render(a, k <= 100 ? 0.0 : 0.8, 0.6, 0.3);
        bbuf.render(bb, 0.8, 0.6, 0.3);
        if (k > 100) expect(a.gain, bb.gain, reason: 'block $k');
      }
    });

    test('clamps the level to 4', () {
      for (final level in [10.0, 4.0]) {
        final band = _band(_table());
        _Buses().render(band, level, 0, 0);
        expect(band.gain, 4.0);
      }
    });
  });

  test('reset clears the filter state', () {
    final band = _band(_table());
    final b = _Buses();
    for (var k = 0; k < 10; k++) {
      b.render(band, 0.8, 0.6, 0.3);
    }
    expect(band.isQuiet, isFalse);
    band.reset();
    expect(band.isQuiet, isTrue);
  });
}
