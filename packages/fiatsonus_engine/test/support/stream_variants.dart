import 'package:fiatsonus_engine/fiatsonus_engine.dart';

/// The grain layers, gurgle bubbles and plops: short bursts whose own onsets
/// the click metric scores.
const Set<StreamLayer> streamGrainLayers = {
  StreamLayer.gurgle,
  StreamLayer.plops,
};

/// Stream without its grain layers, the rush alone; the click metric judges
/// it in Stream's generic checks and in the crossfade switch check.
StreamSoundscape streamWithoutGrains() =>
    StreamSoundscape(solo: {StreamLayer.rush});

/// Only Stream's grain layers; the grain sweep check compares its sweeps
/// with its static renders, and the spot check renders them spot by spot.
StreamSoundscape streamGrainsOnly() =>
    StreamSoundscape(solo: streamGrainLayers);
