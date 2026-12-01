import 'dart:typed_data';

import 'package:fiatsonus_engine/src/core/param_spec.dart';
import 'package:fiatsonus_engine/src/core/soundscape.dart';
import 'package:fiatsonus_engine/src/primitives/noise_table.dart';

/// Forwards everything to [inner] and counts the frames it rendered, so a
/// check can rebuild the soundscape's own timeline (a stopped slot is not
/// rendered, so its time does not advance).
final class CountingSoundscape implements Soundscape {
  CountingSoundscape(this.inner);

  final Soundscape inner;

  /// Frames rendered by [inner] so far.
  int renderedFrames = 0;

  @override
  String get id => inner.id;

  @override
  List<ParamSpec> get params => inner.params;

  @override
  void prepare(int sampleRate, int seed, NoiseBank noise) =>
      inner.prepare(sampleRate, seed, noise);

  @override
  void setParam(String id, double value) => inner.setParam(id, value);

  @override
  void render(Float32List left, Float32List right, int frames) {
    inner.render(left, right, frames);
    renderedFrames += frames;
  }

  @override
  void reset() => inner.reset();

  @override
  int get activeVoices => inner.activeVoices;
}
