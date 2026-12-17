import 'package:fiatsonus_engine/fiatsonus_engine.dart';

/// The grain layers, rustle grains and insect pulses: short bursts whose own
/// onsets the click metric scores.
const Set<ForestLayer> forestGrainLayers = {
  ForestLayer.rustle,
  ForestLayer.crickets,
  ForestLayer.katydids,
};

/// Forest without its grain layers, air and leaves; the click metric judges
/// it in Forest's generic checks and in the crossfade switch check.
ForestSoundscape forestWithoutGrains() => ForestSoundscape(
  solo: {
    for (final layer in ForestLayer.values)
      if (!forestGrainLayers.contains(layer)) layer,
  },
);

/// Only Forest's grain layers; the grain sweep check compares its sweeps
/// with its static renders.
ForestSoundscape forestGrainsOnly() =>
    ForestSoundscape(solo: forestGrainLayers);
