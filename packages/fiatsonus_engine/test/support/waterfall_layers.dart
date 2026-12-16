import 'package:fiatsonus_engine/fiatsonus_engine.dart';
import 'package:fiatsonus_engine/src/soundscapes/waterfall/waterfall_recipe.dart';

/// The waterfall layers that sound, in enum order: a layer left at gain 0 (the
/// contract's fallback) renders nothing and is left out.
List<WaterfallLayer> soundingWaterfallLayers() => [
  for (final layer in WaterfallLayer.values)
    if (switch (layer) {
      WaterfallLayer.motion => WaterfallRecipe.motionGain > 0,
      WaterfallLayer.weight => WaterfallRecipe.weightGain > 0,
      WaterfallLayer.pool => WaterfallRecipe.poolGain > 0,
      _ => true,
    })
      layer,
];
