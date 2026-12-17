import 'dart:typed_data';

import 'package:fiatsonus_engine/fiatsonus_engine.dart';
import 'package:fiatsonus_engine/offline.dart';
import 'package:test/test.dart';

import '../support/fake_soundscape.dart';
import '../support/forest_variants.dart';
import '../support/grain_sweep.dart';
import 'soundscape_checks.dart';

const _config = SoundscapeCheckConfig(
  id: 'forest',
  lufsMin: -21.0,
  lufsMax: -19.0,
  // The edge and corner renders measure -27.22 (every param 0, 48 kHz) to
  // -17.03 (every param 1, 44.1 kHz): widened by 3 LU and rounded out.
  edgeLufsMin: -31.0,
  edgeLufsMax: -14.0,
  levelSeconds: 600,
  // Kept at 0.5 while the fade-law check passes at both rates (the limiter
  // must stay linear, peak under 16000). The 55 s default render peaks at
  // 7428 (44.1 kHz) and 7566 (48 kHz) at 0.5.
  stressGain: 0.5,
  // The click metric judges air and leaves only: an insect pulse after
  // silence scores far above the limit 12. Judging the full mix failed every
  // click assertion but the 44.1 kHz insects sweep: maxJumpZ 12.95 (insects
  // sweep, 48 kHz), 15.45 / 20.59 (warmth), 13.96 / 13.55 (wind), 15.07 /
  // 18.18 (toggle), 13.96 / 13.06 (edges), 13.79 / 15.20 (20 cycles), at
  // 44.1 / 48 kHz. The grain layers get the relative sweep check below.
  makeClickScape: forestWithoutGrains,
);

/// Params of the grain sweep check, each swept with every other param at its
/// default.
const _grainSweepParams = ['insects', 'warmth', 'wind'];

/// Host of the grain sweep's negative: the fewest insects at the slowest
/// chirp rate, so the click can land in a gap between pulses.
const _clickHostBase = {'insects': 0.0, 'warmth': 0.0};

/// Wind value at which the negative's click fires. At 0.5 the click landed
/// on a pulse at 44.1 kHz (ratio 0.77 / 2.29 at 44.1 / 48 kHz); at 0.25 it
/// lands in a gap (6.32 / 6.05). Wind <= 0.5 keeps the rustle silent.
const _clickThreshold = 0.25;

/// Smallest ratio the negative must reach.
const _negativeMinRatio = 2.0;

void main() {
  defineSoundscapeChecks(_config);

  group('S8: a master fault resets the forest', () {
    for (final rate in checkRates) {
      test('$rate Hz', () {
        final forest = ForestSoundscape();
        final fake = FakeSoundscape(left: 0, right: 0)..faultAtBlock = 400;
        final master = Master(sampleRate: rate, seed: 1)
          ..add(forest)
          ..add(fake)
          ..start(forest.id)
          ..start(fake.id);
        final out = Int16List(kBlockFrames * 2);
        for (var b = 0; b < 400; b++) {
          master.render(out, kBlockFrames);
        }
        expect(forest.isQuiet, isFalse);

        master.render(out, kBlockFrames);
        expect(out, everyElement(0));
        expect(master.faultBlocks, 1);
        expect(forest.isQuiet, isTrue);

        master.render(out, kBlockFrames);
        expect(forest.isQuiet, isFalse);
        expect(master.faultBlocks, 1);
      });
    }
  });

  group('grain sweeps click no more than the static grains', () {
    for (final rate in checkRates) {
      for (final paramId in _grainSweepParams) {
        test('$rate Hz: $paramId 0 -> 1 -> 0', () {
          final ratio = grainSweepRatio(forestGrainsOnly, rate, paramId, {});
          print('SWEEP $rate Hz $paramId: $ratio');
          expect(
            ratio,
            lessThanOrEqualTo(grainSweepTolerance),
            reason: 'sweep / static maxJumpZ = $ratio',
          );
        });
      }

      test('$rate Hz: a click on a wind change fails the comparison '
          '(insects 0, warmth 0)', () {
        final ratio = grainSweepRatio(
          () => ClickOnRise(
            forestGrainsOnly(),
            'wind',
            0.1,
            threshold: _clickThreshold,
          ),
          rate,
          'wind',
          _clickHostBase,
        );
        print('SWEEP NEGATIVE $rate Hz wind: $ratio');
        expect(
          ratio,
          greaterThanOrEqualTo(_negativeMinRatio),
          reason: 'sweep / static maxJumpZ = $ratio',
        );
      });
    }
  });

  group('level over seeds', () {
    test('48000 Hz: seeds 1..10, 10 s..600 s, in band and no DC', () {
      final levels = <double>[];
      for (var seed = 1; seed <= 10; seed++) {
        final run = renderMaster(
          ForestSoundscape(),
          rate: 48000,
          seconds: 600,
          seed: seed,
        );
        levels.add(run.lufs(10, 600));
        for (final channel in [0, 1]) {
          expect(
            dcOffset(run.out, run.frames, channel).abs(),
            lessThan(maxDc),
            reason: 'seed $seed: DC channel $channel',
          );
        }
      }
      print('SEED LUFS: ${levels.map((l) => l.toStringAsFixed(2)).join(' ')}');
      for (var i = 0; i < levels.length; i++) {
        expect(
          levels[i],
          inInclusiveRange(_config.lufsMin, _config.lufsMax),
          reason: 'seed ${i + 1}',
        );
      }
    });
  });
}
