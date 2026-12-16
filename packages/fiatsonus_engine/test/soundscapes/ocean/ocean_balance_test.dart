import 'package:fiatsonus_engine/src/soundscapes/ocean/ocean.dart';
import 'package:fiatsonus_engine/src/soundscapes/ocean/ocean_recipe.dart';
import 'package:test/test.dart';

import '../../checks/soundscape_checks.dart';

/// Standard loudness over 10..120 s of a 120 s master render of [layer]
/// solo at 48 kHz, seed 1.
double _lufs(OceanLayer layer, Map<String, double> params) => renderMaster(
  Ocean(solo: {layer}),
  rate: 48000,
  seconds: 120,
  params: params,
).lufs(10, 120);

/// LU under the waves solo at the same params; each within ± 3.
const _targets = <OceanLayer, double>{
  OceanLayer.swell: 16,
  OceanLayer.foam: 13,
  OceanLayer.wind: 17,
  OceanLayer.pebble: 15,
};

/// Far surf LU under the waves solo (the F pick), within ± 3.
const _farSurfUnder = 18.0;

/// Pebbles are measured at Beach 1 (silent at the default 0).
Map<String, double> _params(OceanLayer layer) =>
    layer == OceanLayer.pebble ? const {'beach': 1.0} : const {};

void main() {
  final under = <OceanLayer, double>{};

  setUpAll(() {
    final waves = _lufs(OceanLayer.waves, const {});
    final wavesBeach = _lufs(OceanLayer.waves, const {'beach': 1.0});
    for (final layer in _targets.keys) {
      final p = _params(layer);
      under[layer] = (p.isEmpty ? waves : wavesBeach) - _lufs(layer, p);
    }
    if (OceanRecipe.farSurfGain != 0.0) {
      under[OceanLayer.farSurf] = waves - _lufs(OceanLayer.farSurf, const {});
    }
  });

  for (final MapEntry(key: layer, value: target) in _targets.entries) {
    test('${layer.name} sits $target ± 3 LU under the waves', () {
      final u = under[layer]!;
      expect(u, inInclusiveRange(target - 3, target + 3), reason: '$u LU');
    });
  }

  test('farSurf sits $_farSurfUnder ± 3 LU under the waves', () {
    final u = under[OceanLayer.farSurf]!;
    expect(
      u,
      inInclusiveRange(_farSurfUnder - 3, _farSurfUnder + 3),
      reason: '$u LU',
    );
  }, skip: OceanRecipe.farSurfGain == 0.0 ? 'farSurfGain is neutral' : false);
}
