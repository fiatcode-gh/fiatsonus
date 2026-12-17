import 'dart:typed_data';

import 'package:fiatsonus_engine/fiatsonus_engine.dart';
import 'package:fiatsonus_engine/offline.dart';

import '../checks/soundscape_checks.dart';

/// Static values whose renders set the grain sweep's reference.
const grainStaticValues = [0.0, 0.25, 0.5, 0.75, 1.0];

/// Largest allowed ratio of a grain sweep's click metric to its reference.
const grainSweepTolerance = 1.25;

/// `maxJumpZ` of a [paramId] sweep of [make]'s soundscape, divided by the
/// largest `maxJumpZ` of its static renders over [grainStaticValues], with
/// [base] held in both.
double grainSweepRatio(
  Soundscape Function() make,
  int rate,
  String paramId,
  Map<String, double> base,
) {
  final sweep = renderSweep(make(), rate: rate, paramId: paramId, base: base);
  var reference = 0.0;
  for (final v in grainStaticValues) {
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
/// rises from below [threshold] to [threshold] or more, adds [amplitude] to
/// the first frame of the next rendered block: a click caused by a param
/// change.
final class ClickOnRise implements Soundscape {
  ClickOnRise(this.inner, this.paramId, this.amplitude, {this.threshold = 0.5});

  final Soundscape inner;
  final String paramId;
  final double amplitude;
  final double threshold;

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
    if (last != null && last < threshold && value >= threshold) _armed = true;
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
