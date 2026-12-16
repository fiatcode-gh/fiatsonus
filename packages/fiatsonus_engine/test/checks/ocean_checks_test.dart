import 'dart:typed_data';

import 'package:fiatsonus_engine/fiatsonus_engine.dart';
import 'package:test/test.dart';

import '../support/fake_soundscape.dart';
import '../support/grain_sweep.dart';
import '../support/ocean_variants.dart';
import 'soundscape_checks.dart';

const _config = SoundscapeCheckConfig(
  id: 'ocean',
  lufsMin: -21.0,
  lufsMax: -19.0,
  edgeLufsMin: -50.0,
  edgeLufsMax: -8.0,
  levelSeconds: 600,
  // Kept at 0.49 while the fade-law check passes at both rates (the limiter
  // must stay linear, peak under 16000). The 55 s default render peaks at
  // 14835 (44.1 kHz) and 12906 (48 kHz) at 0.49.
  stressGain: 0.49,
  makeClickScape: oceanWithoutGrains,
);

/// Params of the grain sweep check; wind has no path into the grains.
const _grainSweepParams = ['size', 'rhythm', 'distance', 'beach'];

/// Held in every grain sweep and static render: pebble drag on.
const _grainSweepBase = {'beach': 1.0};

/// Held in the size-click negative with pebbles on: at Distance 1 the grain
/// bus is quiet, so backwash pebbles firing at the click instant cannot mask
/// the click (at Distance 0.3 they did: ratio 0.98 / 1.17).
const _grainClickBase = {'beach': 1.0, 'distance': 1.0};

/// Params of the bubble sweep check; pebbles are off, so beach is held.
const _bubbleSweepParams = ['size', 'rhythm', 'distance'];

/// Held in every bubble sweep and static render: no pebbles, so the grains
/// are bubbles only.
const _bubbleSweepBase = {'beach': 0.0};

/// A 60 s render of [scape] with [params].
MasterRun _render(Ocean scape, int rate, Map<String, double> params) =>
    renderMaster(scape, rate: rate, seconds: 60, params: params);

/// Loudness over 10 s..60 s of a 60 s render of [scape] with [params].
double _lufs(Ocean scape, int rate, Map<String, double> params) =>
    _render(scape, rate, params).lufs(10, 60);

void main() {
  defineSoundscapeChecks(_config);

  group('S8: a master fault resets the ocean', () {
    for (final rate in checkRates) {
      test('$rate Hz', () {
        final ocean = Ocean();
        final fake = FakeSoundscape(left: 0, right: 0)..faultAtBlock = 400;
        final master = Master(sampleRate: rate, seed: 1)
          ..add(ocean)
          ..add(fake)
          ..start(ocean.id)
          ..start(fake.id);
        final out = Int16List(kBlockFrames * 2);
        for (var b = 0; b < 400; b++) {
          master.render(out, kBlockFrames);
        }
        expect(ocean.isQuiet, isFalse);

        master.render(out, kBlockFrames);
        expect(out, everyElement(0));
        expect(master.faultBlocks, 1);
        expect(ocean.isQuiet, isTrue);

        master.render(out, kBlockFrames);
        expect(ocean.isQuiet, isFalse);
        expect(master.faultBlocks, 1);
      });
    }
  });

  group('S4: no layer is hidden', () {
    const configurations = <String, Map<String, double>>{
      'defaults': {},
      'size 0': {'size': 0.0},
      'rhythm 0': {'rhythm': 0.0},
      'distance 0': {'distance': 0.0},
      'beach 1': {'beach': 1.0},
      'wind 0': {'wind': 0.0},
    };
    for (final rate in checkRates) {
      for (final MapEntry(key: name, value: params) in configurations.entries) {
        test('$rate Hz: $name', () {
          final specs = Ocean().params;
          double value(String id) =>
              params[id] ?? specs.firstWhere((s) => s.id == id).defaultValue;
          final full = _lufs(Ocean(), rate, params);
          for (final layer in OceanLayer.values) {
            final off =
                (layer == OceanLayer.pebble && value('beach') == 0) ||
                (layer == OceanLayer.wind && value('wind') == 0);
            if (off) {
              final run = _render(Ocean(solo: {layer}), rate, params);
              expect(
                run.out.skip(run.at(5) * 2).every((s) => s == 0),
                isTrue,
                reason: '${layer.name} is off',
              );
              continue;
            }
            expect(
              _lufs(Ocean(solo: {layer}), rate, params),
              greaterThanOrEqualTo(full - 22.0),
              reason: '${layer.name} (full mix $full LUFS)',
            );
          }
        });
      }
    }
  });

  group('foam and pebble drag are audible at Distance 0', () {
    for (final rate in checkRates) {
      test('$rate Hz', () {
        const params = {'distance': 0.0, 'beach': 1.0};
        final full = _lufs(Ocean(), rate, params);
        for (final layer in [OceanLayer.foam, OceanLayer.pebble]) {
          expect(
            _lufs(Ocean(solo: {layer}), rate, params),
            greaterThanOrEqualTo(full - 18.0),
            reason: '${layer.name} (full mix $full LUFS)',
          );
        }
      });
    }
  });

  group('grain sweeps click no more than the static grains', () {
    for (final rate in checkRates) {
      for (final paramId in _grainSweepParams) {
        test('$rate Hz: $paramId 0 -> 1 -> 0', () {
          final ratio = grainSweepRatio(
            oceanGrainsOnly,
            rate,
            paramId,
            _grainSweepBase,
          );
          expect(
            ratio,
            lessThanOrEqualTo(grainSweepTolerance),
            reason: 'sweep / static maxJumpZ = $ratio',
          );
        });
      }

      test('$rate Hz: a click on a size change fails the comparison', () {
        final ratio = grainSweepRatio(
          () => ClickOnRise(oceanGrainsOnly(), 'size', 0.1),
          rate,
          'size',
          _grainClickBase,
        );
        expect(
          ratio,
          greaterThan(grainSweepTolerance),
          reason: 'sweep / static maxJumpZ = $ratio',
        );
      });

      for (final paramId in _bubbleSweepParams) {
        test('$rate Hz: bubbles only, $paramId 0 -> 1 -> 0', () {
          final ratio = grainSweepRatio(
            oceanGrainsOnly,
            rate,
            paramId,
            _bubbleSweepBase,
          );
          expect(
            ratio,
            lessThanOrEqualTo(grainSweepTolerance),
            reason: 'sweep / static maxJumpZ = $ratio',
          );
        });
      }

      test('$rate Hz: bubbles only, a click on a size change fails the '
          'comparison', () {
        final ratio = grainSweepRatio(
          () => ClickOnRise(oceanGrainsOnly(), 'size', 0.1),
          rate,
          'size',
          _bubbleSweepBase,
        );
        expect(
          ratio,
          greaterThan(grainSweepTolerance),
          reason: 'sweep / static maxJumpZ = $ratio',
        );
      });
    }
  });
}
