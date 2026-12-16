import 'dart:typed_data';

import 'package:fiatsonus_engine/fiatsonus_engine.dart';
import 'package:fiatsonus_engine/offline.dart';
import 'package:fiatsonus_engine/src/soundscapes/ocean/ocean_recipe.dart';
import 'package:test/test.dart';

import '../support/fake_soundscape.dart';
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

/// Static values whose renders set the grain sweep's reference.
const _grainStaticValues = [0.0, 0.25, 0.5, 0.75, 1.0];

/// Largest allowed ratio of a grain sweep's click metric to its reference.
const _grainSweepTolerance = 1.25;

/// `maxJumpZ` of a [paramId] sweep of [make]'s soundscape, divided by the
/// largest `maxJumpZ` of its static renders over [_grainStaticValues], with
/// [base] held in both.
double _grainSweepRatio(
  Soundscape Function() make,
  int rate,
  String paramId,
  Map<String, double> base,
) {
  final sweep = renderSweep(make(), rate: rate, paramId: paramId, base: base);
  var reference = 0.0;
  for (final v in _grainStaticValues) {
    final run = renderMaster(
      make(),
      rate: rate,
      seconds: sweepSeconds,
      params: {...base, paramId: v},
    );
    final z = maxJumpZ(run.out, run.frames);
    if (z > reference) reference = z;
  }
  return maxJumpZ(sweep.out, sweep.frames) / reference;
}

/// Forwards everything to [inner] and, once, after [paramId]'s set value
/// rises from below 0.5 to 0.5 or more, adds [amplitude] to the first frame
/// of the next rendered block: a click caused by a param change.
final class _ClickOnRise implements Soundscape {
  _ClickOnRise(this.inner, this.paramId, this.amplitude);

  final Soundscape inner;
  final String paramId;
  final double amplitude;

  double? _last;
  bool _armed = false;
  bool _fired = false;

  @override
  String get id => inner.id;

  @override
  List<ParamSpec> get params => inner.params;

  @override
  void prepare(int sampleRate, int seed, NoiseBank noise) =>
      inner.prepare(sampleRate, seed, noise);

  @override
  void setParam(String id, double value) {
    inner.setParam(id, value);
    if (id != paramId) return;
    final last = _last;
    if (last != null && last < 0.5 && value >= 0.5) _armed = true;
    _last = value;
  }

  @override
  void render(Float32List left, Float32List right, int frames) {
    inner.render(left, right, frames);
    if (!_armed || _fired) return;
    left[0] += amplitude;
    right[0] += amplitude;
    _fired = true;
  }

  @override
  void reset() => inner.reset();

  @override
  int get activeVoices => inner.activeVoices;
}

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
                (layer == OceanLayer.wind && value('wind') == 0) ||
                (layer == OceanLayer.farSurf && OceanRecipe.farSurfGain == 0.0);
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
          final ratio = _grainSweepRatio(
            oceanGrainsOnly,
            rate,
            paramId,
            _grainSweepBase,
          );
          expect(
            ratio,
            lessThanOrEqualTo(_grainSweepTolerance),
            reason: 'sweep / static maxJumpZ = $ratio',
          );
        });
      }

      test('$rate Hz: a click on a size change fails the comparison', () {
        final ratio = _grainSweepRatio(
          () => _ClickOnRise(oceanGrainsOnly(), 'size', 0.1),
          rate,
          'size',
          _grainClickBase,
        );
        expect(
          ratio,
          greaterThan(_grainSweepTolerance),
          reason: 'sweep / static maxJumpZ = $ratio',
        );
      });

      for (final paramId in _bubbleSweepParams) {
        test('$rate Hz: bubbles only, $paramId 0 -> 1 -> 0', () {
          final ratio = _grainSweepRatio(
            oceanGrainsOnly,
            rate,
            paramId,
            _bubbleSweepBase,
          );
          expect(
            ratio,
            lessThanOrEqualTo(_grainSweepTolerance),
            reason: 'sweep / static maxJumpZ = $ratio',
          );
        });
      }

      test('$rate Hz: bubbles only, a click on a size change fails the '
          'comparison', () {
        final ratio = _grainSweepRatio(
          () => _ClickOnRise(oceanGrainsOnly(), 'size', 0.1),
          rate,
          'size',
          _bubbleSweepBase,
        );
        expect(
          ratio,
          greaterThan(_grainSweepTolerance),
          reason: 'sweep / static maxJumpZ = $ratio',
        );
      });
    }
  });
}
