import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fiatsonus_engine/src/core/engine_constants.dart';
import 'package:fiatsonus_engine/src/primitives/noise_table.dart';
import 'package:fiatsonus_engine/src/primitives/rng.dart';
import 'package:fiatsonus_engine/src/soundscapes/ocean/ocean_recipe.dart';
import 'package:fiatsonus_engine/src/soundscapes/ocean/ocean_wave.dart';
import 'package:test/test.dart';

const _rates = [44100, 48000];
final _banks = <int, NoiseBank>{};

NoiseBank _bank(int rate) =>
    _banks.putIfAbsent(rate, () => NoiseBank(rate, Rng.mix(1, 1)));

const double _size = 0.8;
const double _breakHz = 5000;
const double _washEndHz = 800;

OceanWave _wave(
  int rate, {
  int offset = 0,
  double build = 2.0,
  double brk = 0.5,
  double wash = 4.0,
  bool thump = false,
  bool spilling = false,
}) => OceanWave()
  ..prepare(rate)
  ..begin(
    offset: offset,
    size: _size,
    buildSeconds: build,
    breakSeconds: brk,
    washSeconds: wash,
    pan: 0.2,
    breakHz: _breakHz,
    washEndHz: _washEndHz,
    pinkPos: 1000,
    whitePos: 2000,
    thump: thump,
    thumpDecaySeconds: 0.7,
    brownChannel: 1,
    brownPos: 3000,
    spilling: spilling,
  );

/// Renders [wave] alone for [blocks] blocks with the roughness walks held
/// at [pinkWalk]/[whiteWalk] and returns the joined bus.
(Float32List, Float32List) _render(
  OceanWave wave,
  NoiseBank bank,
  int blocks, {
  double pinkWalk = 0.0,
  double whiteWalk = 0.0,
}) {
  final left = Float32List(blocks * kBlockFrames);
  final right = Float32List(blocks * kBlockFrames);
  final bl = Float32List(kBlockFrames);
  final br = Float32List(kBlockFrames);
  for (var b = 0; b < blocks; b++) {
    bl.fillRange(0, kBlockFrames, 0.0);
    br.fillRange(0, kBlockFrames, 0.0);
    wave.render(
      bank,
      bl,
      br,
      kBlockFrames,
      audible: true,
      pinkWalk: pinkWalk,
      whiteWalk: whiteWalk,
    );
    left.setAll(b * kBlockFrames, bl);
    right.setAll(b * kBlockFrames, br);
  }
  return (left, right);
}

int _blocksFor(OceanWave w, int offset) =>
    (offset + w.lengthFrames) ~/ kBlockFrames + 2;

void main() {
  for (final rate in _rates) {
    group('$rate Hz', () {
      test('phase lengths are converted to frames at begin', () {
        final w = _wave(rate);
        expect(w.buildFrames, (2.0 * rate).round());
        expect(w.breakFrames, (0.5 * rate).round());
        expect(w.washFrames, (4.0 * rate).round());
        expect(w.riseFrames, (OceanRecipe.breakRiseSeconds * rate).round());
        expect(w.lengthFrames, w.buildFrames + w.breakFrames + w.washFrames);
        final short = _wave(rate, brk: 0.2);
        expect(short.riseFrames, short.breakFrames ~/ 2);
      });

      test('level follows the shape table', () {
        final w = _wave(rate);
        final b = w.buildFrames;
        final k = w.breakFrames;
        final r = w.riseFrames;
        final end = w.lengthFrames;
        expect(w.levelAt(0), 0.0);
        expect(w.levelAt(b ~/ 2), closeTo(OceanRecipe.buildLevel * 0.25, 1e-3));
        expect(w.levelAt(b), closeTo(OceanRecipe.buildLevel, 1e-12));
        expect(w.levelAt(b + r), closeTo(1.0, 1e-12));
        expect(w.levelAt(b + k - 1), closeTo(1.0, 1e-12));
        expect(w.levelAt(b + k), closeTo(1.0, 1e-12));
        expect(
          w.levelAt(b + k + w.washFrames ~/ 2),
          closeTo(
            math.pow(0.5, OceanRecipe.washCurve) +
                OceanRecipe.backwashLevel * OceanRecipe.backwashBump(0.5),
            1e-3,
          ),
        );
        expect(w.levelAt(end), 0.0);
        expect(w.levelAt(end + 1000), 0.0);
        expect(w.levelAt(end - 1), greaterThan(0.0));
      });

      test('the backwash bump peaks at backwashCentre', () {
        final w = _wave(rate);
        final b = w.buildFrames;
        final k = w.breakFrames;
        final wash = w.washFrames;
        const c = OceanRecipe.backwashCentre;
        const h = OceanRecipe.backwashHalfWidth;
        expect(
          w.levelAt(b + k + (c * wash).round()),
          closeTo(
            math.pow(1.0 - c, OceanRecipe.washCurve) +
                OceanRecipe.backwashLevel,
            1e-3,
          ),
        );
        expect(
          w.levelAt(b + k + ((c - h) * wash).round()),
          closeTo(math.pow(1.0 - (c - h), OceanRecipe.washCurve), 1e-3),
        );
        expect(w.levelAt(w.lengthFrames), 0.0);
      });

      test('low-pass follows the shape table', () {
        final w = _wave(rate);
        final b = w.buildFrames;
        final k = w.breakFrames;
        final r = w.riseFrames;
        expect(w.lowPassHzAt(0), closeTo(300, 1e-9));
        expect(w.lowPassHzAt(b), closeTo(1500, 1e-9));
        expect(w.lowPassHzAt(b - 1), closeTo(1500, 0.1));
        expect(w.lowPassHzAt(b + r), closeTo(_breakHz, 1e-9));
        expect(w.lowPassHzAt(b + k), closeTo(_breakHz, 1e-9));
        expect(w.lowPassHzAt(w.lengthFrames), closeTo(_washEndHz, 1e-9));
      });

      test('white amount rises in the break and moves to washWhiteEnd in '
          'the wash', () {
        final w = _wave(rate);
        final b = w.buildFrames;
        final k = w.breakFrames;
        final r = w.riseFrames;
        expect(w.whiteAt(0), 0.0);
        expect(w.whiteAt(b - 1), 0.0);
        expect(w.whiteAt(b), 0.0);
        expect(w.whiteAt(b + r), closeTo(OceanRecipe.whiteMix, 1e-12));
        expect(w.whiteAt(b + k), closeTo(OceanRecipe.whiteMix, 1e-12));
        expect(
          w.whiteAt(b + k + w.washFrames ~/ 2),
          closeTo((OceanRecipe.whiteMix + OceanRecipe.washWhiteEnd) / 2, 1e-3),
        );
        expect(w.whiteAt(w.lengthFrames), 0.0);
      });

      test('pink amount falls to surfPink in the break and moves to '
          'washPinkEnd in the wash', () {
        final w = _wave(rate);
        final b = w.buildFrames;
        final k = w.breakFrames;
        final r = w.riseFrames;
        expect(w.pinkAt(0), 1.0);
        expect(w.pinkAt(b), closeTo(1.0, 1e-12));
        expect(w.pinkAt(b + r), closeTo(OceanRecipe.surfPink, 1e-12));
        expect(w.pinkAt(b + k), closeTo(OceanRecipe.surfPink, 1e-12));
        expect(
          w.pinkAt(b + k + w.washFrames ~/ 2),
          closeTo((OceanRecipe.surfPink + OceanRecipe.washPinkEnd) / 2, 1e-9),
        );
        expect(
          w.pinkAt(w.lengthFrames),
          closeTo(OceanRecipe.washPinkEnd, 1e-12),
        );
      });

      test('the wash low-pass never rises above the break low-pass', () {
        final w = OceanWave()
          ..prepare(rate)
          ..begin(
            offset: 0,
            size: _size,
            buildSeconds: 2.0,
            breakSeconds: 0.5,
            washSeconds: 4.0,
            pan: 0.2,
            breakHz: 5000,
            washEndHz: 9000,
            pinkPos: 1000,
            whitePos: 2000,
            thump: false,
            thumpDecaySeconds: 0.7,
            brownChannel: 1,
            brownPos: 3000,
            spilling: false,
          );
        expect(w.lowPassHzAt(w.lengthFrames), closeTo(5000, 1e-9));
      });

      test('foam drive: 0 in the build, size × foamBreak × s in the break, '
          'size × (1 − x)² in the wash', () {
        final w = _wave(rate);
        final b = w.buildFrames;
        final k = w.breakFrames;
        final r = w.riseFrames;
        expect(w.foamDriveAt(0), 0.0);
        expect(w.foamDriveAt(b - 1), 0.0);
        expect(w.foamDriveAt(b), 0.0);
        expect(
          w.foamDriveAt(b + r),
          closeTo(_size * OceanRecipe.foamBreak, 1e-12),
        );
        expect(
          w.foamDriveAt(b + k - 1),
          closeTo(_size * OceanRecipe.foamBreak, 1e-12),
        );
        expect(w.foamDriveAt(b + k), closeTo(_size, 1e-12));
        expect(w.foamDriveAt(w.lengthFrames), 0.0);
        expect(w.foamDriveAt(w.lengthFrames + 5), 0.0);
      });

      test('pebble drive: uprush and backwash weights over the wash, 0 '
          'elsewhere', () {
        final w = _wave(rate);
        final b = w.buildFrames;
        final k = w.breakFrames;
        const c = OceanRecipe.backwashCentre;
        expect(w.pebbleDriveAt(0), 0.0);
        expect(w.pebbleDriveAt(b + k - 1), 0.0);
        expect(
          w.pebbleDriveAt(b + k),
          closeTo(_size * OceanRecipe.pebbleUprushWeight, 1e-12),
        );
        expect(
          w.pebbleDriveAt(b + k + (c * w.washFrames).round()),
          closeTo(
            _size *
                (OceanRecipe.pebbleUprushWeight * math.pow(1.0 - c, 2) +
                    OceanRecipe.pebbleBackwashWeight),
            1e-3,
          ),
        );
        expect(w.pebbleDriveAt(w.lengthFrames), 0.0);
      });

      test('a spilling wave rises slower, breaks duller and never '
          'thumps', () {
        final slow = _wave(rate, brk: 1.0, spilling: true);
        expect(
          slow.riseFrames,
          (OceanRecipe.spillRiseFactor * OceanRecipe.breakRiseSeconds * rate)
              .round(),
        );
        final short = _wave(rate, brk: 0.5, spilling: true);
        expect(short.riseFrames, short.breakFrames ~/ 2);
        expect(
          slow.lowPassHzAt(slow.buildFrames + slow.riseFrames),
          closeTo(_breakHz * OceanRecipe.spillBreakHzFactor, 1e-9),
        );
        final capped = OceanWave()
          ..prepare(rate)
          ..begin(
            offset: 0,
            size: _size,
            buildSeconds: 2.0,
            breakSeconds: 0.5,
            washSeconds: 4.0,
            pan: 0.2,
            breakHz: 3000,
            washEndHz: 2500,
            pinkPos: 1000,
            whitePos: 2000,
            thump: false,
            thumpDecaySeconds: 0.7,
            brownChannel: 1,
            brownPos: 3000,
            spilling: true,
          );
        expect(capped.lowPassHzAt(capped.lengthFrames), closeTo(2100, 1e-9));
        const offset = 37;
        final bank = _bank(rate);
        final thumped = _wave(
          rate,
          offset: offset,
          spilling: true,
          thump: true,
        );
        final blocks = _blocksFor(thumped, offset);
        final a = _render(thumped, bank, blocks);
        final b = _render(
          _wave(rate, offset: offset, spilling: true),
          bank,
          blocks,
        );
        expect(a.$1, orderedEquals(b.$1));
        expect(a.$2, orderedEquals(b.$2));
      });

      test('roughness walks never touch the build', () {
        const offset = 37;
        final bank = _bank(rate);
        final w = _wave(rate, offset: offset);
        final blocks = _blocksFor(w, offset);
        final rough = _render(w, bank, blocks, pinkWalk: 1.0, whiteWalk: -1.0);
        final plain = _render(_wave(rate, offset: offset), bank, blocks);
        final frames =
            ((offset + w.buildFrames) ~/ kBlockFrames) * kBlockFrames;
        expect(frames, greaterThan(0));
        expect(
          rough.$1.sublist(0, frames),
          orderedEquals(plain.$1.sublist(0, frames)),
        );
        expect(
          rough.$2.sublist(0, frames),
          orderedEquals(plain.$2.sublist(0, frames)),
        );
      });

      test('roughness walks move the break and the wash', () {
        const offset = 37;
        final bank = _bank(rate);
        final w = _wave(rate, offset: offset);
        final blocks = _blocksFor(w, offset);
        final rough = _render(w, bank, blocks, pinkWalk: 1.0, whiteWalk: -1.0);
        final plain = _render(_wave(rate, offset: offset), bank, blocks);
        final build = ((offset + w.buildFrames) ~/ kBlockFrames) * kBlockFrames;
        expect(
          rough.$1.sublist(0, build),
          orderedEquals(plain.$1.sublist(0, build)),
        );
        expect(
          rough.$2.sublist(0, build),
          orderedEquals(plain.$2.sublist(0, build)),
        );
        final peak = offset + w.buildFrames + w.riseFrames;
        var moved = false;
        for (var i = peak; i < rough.$1.length && !moved; i++) {
          moved = rough.$1[i] != plain.$1[i] || rough.$2[i] != plain.$2[i];
        }
        expect(moved, isTrue);
      }, skip: OceanRecipe.roughDepth == 0.0 ? 'roughDepth is neutral' : false);

      test('a wave alone is 0 before its offset and ends on its length', () {
        const offset = 100;
        final w = _wave(rate, offset: offset, build: 1.5, brk: 0.3, wash: 3);
        expect(w.isActive, isTrue);
        final bank = _bank(rate);
        final (l, r) = _render(w, bank, _blocksFor(w, offset));
        for (var i = 0; i < offset; i++) {
          expect(l[i], 0.0, reason: 'L $i');
          expect(r[i], 0.0, reason: 'R $i');
        }
        expect(l.any((x) => x != 0.0), isTrue);
        final end = offset + w.lengthFrames;
        for (var i = end - 1; i < l.length; i++) {
          expect(l[i], 0.0, reason: 'L $i');
          expect(r[i], 0.0, reason: 'R $i');
        }
        expect(w.isActive, isFalse);
        expect(w.isQuiet, isTrue);
        expect(w.foamDrive, 0.0);
        expect(w.pebbleDrive, 0.0);
      });

      test('foamDrive reads the end of the last rendered block', () {
        final w = _wave(rate, build: 1.5, brk: 0.3, wash: 3);
        final bank = _bank(rate);
        final inBuild = w.buildFrames ~/ kBlockFrames - 1;
        _render(w, bank, inBuild);
        expect(w.foamDrive, 0.0);
        final inWash = (w.buildFrames + w.breakFrames) ~/ kBlockFrames + 4;
        _render(w, bank, inWash - inBuild);
        expect(w.foamDrive, greaterThan(0.0));
        expect(w.foamDrive, lessThanOrEqualTo(_size));
      });

      test('a thump starts at the break start and only when asked for', () {
        const offset = 37;
        final bank = _bank(rate);
        final plain = _wave(rate, offset: offset);
        final blocks = _blocksFor(plain, offset);
        final a = _render(plain, bank, blocks);
        final again = _render(_wave(rate, offset: offset), bank, blocks);
        expect(again.$1, orderedEquals(a.$1));
        final thumped = _wave(rate, offset: offset, thump: true);
        final b = _render(thumped, bank, blocks);
        var first = -1;
        for (var i = 0; i < a.$1.length; i++) {
          if (a.$1[i] != b.$1[i] || a.$2[i] != b.$2[i]) {
            first = i;
            break;
          }
        }
        // The thump's first frames are tiny (attack ramp through a 90 Hz
        // low-pass) and may vanish in the float32 sum with the wave.
        final onset = offset + plain.buildFrames;
        expect(first, greaterThanOrEqualTo(onset));
        expect(first, lessThan(onset + rate ~/ 1000));
      });

      test('reset deactivates the wave and quiets its filters', () {
        final w = _wave(rate, thump: true);
        final bank = _bank(rate);
        _render(w, bank, (w.buildFrames ~/ kBlockFrames) + 20);
        expect(w.isQuiet, isFalse);
        w.reset();
        expect(w.isActive, isFalse);
        expect(w.isQuiet, isTrue);
        expect(w.foamDrive, 0.0);
        expect(w.pebbleDrive, 0.0);
        final (l, r) = _render(w, bank, 2);
        expect(l, everyElement(0.0));
        expect(r, everyElement(0.0));
      });
    });
  }
}
