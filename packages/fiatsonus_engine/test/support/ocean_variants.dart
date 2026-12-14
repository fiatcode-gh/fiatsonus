import 'package:fiatsonus_engine/fiatsonus_engine.dart';

/// The grain layers, bubble and pebble grains: short bursts whose own onsets
/// the click metric scores.
const Set<OceanLayer> oceanGrainLayers = {OceanLayer.foam, OceanLayer.pebble};

/// Ocean without its grain layers; the click metric judges it in Ocean's
/// generic checks and in the crossfade switch check.
Ocean oceanWithoutGrains() => Ocean(
  solo: {
    for (final layer in OceanLayer.values)
      if (!oceanGrainLayers.contains(layer)) layer,
  },
);

/// Only Ocean's grain layers; the grain sweep check compares its sweeps
/// with its static renders.
Ocean oceanGrainsOnly() => Ocean(solo: oceanGrainLayers);
