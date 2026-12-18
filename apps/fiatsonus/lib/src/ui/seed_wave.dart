import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';

/// The number of half-waves the seed wave has.
const int _halfWaves = 11;

/// The hero's seed wave: a seed and a wave that grows from it, drawn after
/// the kit's construction (it is not the logo). While [playing] its swells
/// follow a smoothed envelope of [level]; still otherwise, under reduced
/// motion and while its ticker is muted.
final class SeedWave extends StatefulWidget {
  const SeedWave({super.key, required this.playing, required this.level});

  final bool playing;

  /// The output level in dBFS, null while there is none; read once per frame.
  final ValueListenable<double?> level;

  @override
  State<SeedWave> createState() => _SeedWaveState();
}

final class _SeedWaveState extends State<SeedWave>
    with TickerProviderStateMixin {
  late final AnimationController _settle = AnimationController(
    vsync: this,
    duration: AppMotion.settle,
  );
  late final Ticker _ticker = createTicker(_tick);
  final SeedWaveEnvelope _envelope = SeedWaveEnvelope(_halfWaves);
  Duration _last = Duration.zero;

  void _tick(Duration elapsed) {
    _envelope.advance(
      elapsed - _last,
      SeedWaveEnvelope.loudness(widget.level.value),
    );
    _last = elapsed;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(SeedWave oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    if (MediaQuery.disableAnimationsOf(context)) {
      if (_ticker.isActive) _ticker.stop();
      _envelope.reset();
      _settle.value = widget.playing ? 1 : 0;
    } else if (widget.playing) {
      _settle.forward();
      if (!_ticker.isActive) {
        _envelope.reset();
        _last = Duration.zero;
        _ticker.start();
      }
    } else {
      if (_ticker.isActive) _ticker.stop();
      _settle.reverse();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _settle.dispose();
    _envelope.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      width: double.infinity,
      height: AppSize.waveHeight,
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _SeedWavePainter(
            repaint: Listenable.merge([_settle, _envelope]),
            settle: _settle,
            envelope: _envelope,
            color: Theme.of(context).colorScheme.primary,
            reducedMotion: MediaQuery.disableAnimationsOf(context),
          ),
        ),
      ),
    ),
  );
}

final class _SeedWavePainter extends CustomPainter {
  _SeedWavePainter({
    required Listenable repaint,
    required this.settle,
    required this.envelope,
    required this.color,
    required this.reducedMotion,
  }) : super(repaint: repaint);

  final Animation<double> settle;
  final SeedWaveEnvelope envelope;
  final Color color;
  final bool reducedMotion;

  final Float64List _scales = Float64List(_halfWaves);
  final Path _path = Path();
  final Paint _paint = Paint();
  SeedWaveGeometry? _geometry;

  @override
  void paint(Canvas canvas, Size size) {
    final t = Curves.easeInOut.transform(settle.value);
    final geometry = _geometry?.size == size
        ? _geometry!
        : (_geometry = SeedWaveGeometry(size));
    envelope.scalesInto(_scales, reducedMotion ? 0 : t);
    geometry.outline(_path, scales: _scales);
    _paint.color = Color.lerp(
      color.withValues(alpha: AppWave.idleAlpha),
      color,
      t,
    )!;
    canvas.drawPath(_path, _paint);
  }

  @override
  bool shouldRepaint(_SeedWavePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.reducedMotion != reducedMotion;
}

/// The wave's shape in a box: the seed, each half-wave's rest amplitude and
/// the stroke along the wave, sampled once per size.
final class SeedWaveGeometry {
  SeedWaveGeometry(this.size) {
    final width = size.width;
    final height = size.height;
    _mid = height / 2;
    _strokeMax = 0.04 * height;
    seedRadius = 1.6 * _strokeMax;
    seedCenter = Offset(seedRadius, _mid);
    _seed = Rect.fromCircle(center: seedCenter, radius: seedRadius);
    final x0 = 3 * seedRadius;
    final x1 = width - _strokeMax / 2;
    _span = x1 - x0;

    final amax = height / 2 - _strokeMax / 2;
    amplitudes = List<double>.unmodifiable([
      for (var i = 0; i < _halfWaves; i++)
        amax * (0.218 + 0.782 * math.pow(i / (_halfWaves - 1), 1.4)),
    ]);
    final weights = [
      for (var i = 0; i < _halfWaves; i++) 1 + 0.8 * i / (_halfWaves - 1),
    ];
    final unit = _span / weights.fold<double>(0, (a, b) => a + b);
    final starts = Float64List(_halfWaves + 1)..[0] = x0;
    for (var i = 0; i < _halfWaves; i++) {
      starts[i + 1] = starts[i] + weights[i] * unit;
    }

    var count = (_span / _sampleStep).floor() + 1;
    if (x0 + (count - 1) * _sampleStep < x1 - 1e-9) count++;
    _xs = Float64List(count);
    _index = Uint8List(count);
    _peak = Float64List(count);
    _half = Float64List(count);
    _ys = Float64List(count);
    _nx = Float64List(count);
    _ny = Float64List(count);
    var i = 0;
    for (var k = 0; k < count; k++) {
      final x = k == count - 1 ? x1 : x0 + k * _sampleStep;
      while (i < _halfWaves - 1 && x > starts[i + 1]) {
        i++;
      }
      final s = ((x - starts[i]) / (starts[i + 1] - starts[i])).clamp(0.0, 1.0);
      // Even half-waves bulge up, i.e. towards smaller y.
      final sign = i.isEven ? -1.0 : 1.0;
      _xs[k] = x;
      _index[k] = i;
      _peak[k] = sign * amplitudes[i] * math.sin(math.pi * s);
      _half[k] = strokeAt((x - x0) / _span) / 2;
    }
  }

  static const double _sampleStep = 2;

  /// Points per round end cap between its two side points.
  static const int _capSteps = 8;
  static final Float64List _capCos = Float64List.fromList([
    for (var j = 1; j < _capSteps; j++) math.cos(math.pi * j / _capSteps),
  ]);
  static final Float64List _capSin = Float64List.fromList([
    for (var j = 1; j < _capSteps; j++) math.sin(math.pi * j / _capSteps),
  ]);

  final Size size;
  late final Offset seedCenter;
  late final double seedRadius;

  /// Rest peak height of each half-wave, seed side first.
  late final List<double> amplitudes;

  late final double _mid;
  late final double _strokeMax;
  late final double _span;
  late final Rect _seed;
  late final Float64List _xs;
  late final Uint8List _index;
  late final Float64List _peak;
  late final Float64List _half;
  late final Float64List _ys;
  late final Float64List _nx;
  late final Float64List _ny;

  /// Centreline samples (at most size.width / 2 + 1).
  int get sampleCount => _xs.length;

  /// Stroke width at [t] in 0..1 along the wave.
  double strokeAt(double t) => _strokeMax * (0.3 + 0.7 * math.min(t / 0.28, 1));

  /// Resets [into] to the filled outline (seed and wave); half-wave i's
  /// peak is `scales[i] · amplitudes[i]` ([scales] has one entry per
  /// half-wave).
  void outline(Path into, {required Float64List scales}) {
    into.reset();
    final count = _xs.length;
    final last = count - 1;
    for (var k = 0; k < count; k++) {
      _ys[k] = _mid + scales[_index[k]] * _peak[k];
    }
    for (var k = 0; k < count; k++) {
      final a = k == 0 ? 0 : k - 1;
      final b = k == last ? last : k + 1;
      final tx = _xs[b] - _xs[a];
      final ty = _ys[b] - _ys[a];
      final length = math.sqrt(tx * tx + ty * ty);
      _nx[k] = -ty / length;
      _ny[k] = tx / length;
    }

    into.moveTo(_xs[0] + _half[0] * _nx[0], _ys[0] + _half[0] * _ny[0]);
    for (var k = 1; k < count; k++) {
      into.lineTo(_xs[k] + _half[k] * _nx[k], _ys[k] + _half[k] * _ny[k]);
    }
    _cap(into, last, 1);
    for (var k = last; k >= 0; k--) {
      into.lineTo(_xs[k] - _half[k] * _nx[k], _ys[k] - _half[k] * _ny[k]);
    }
    _cap(into, 0, -1);
    into.close();
    into.addOval(_seed);
  }

  /// A half circle around sample [k] from its normal side to the other,
  /// through the tangent ([direction] 1, the tip) or against it (−1, the
  /// wave's start).
  void _cap(Path into, int k, double direction) {
    final h = _half[k];
    final nx = direction * _nx[k];
    final ny = direction * _ny[k];
    // The tangent is the normal turned back a quarter.
    final tx = ny;
    final ty = -nx;
    for (var j = 0; j < _capCos.length; j++) {
      final c = _capCos[j];
      final s = _capSin[j];
      into.lineTo(
        _xs[k] + h * (nx * c + tx * s),
        _ys[k] + h * (ny * c + ty * s),
      );
    }
  }
}

/// The loudness each half-wave shows, 0 (quiet) to 1 (loud), smoothed from
/// the output level with one time constant per half-wave.
final class SeedWaveEnvelope extends ChangeNotifier {
  /// Every value starts at [restLoudness].
  SeedWaveEnvelope(int count)
    : _values = Float64List(count)..fillRange(0, count, restLoudness),
      _tau = Float64List.fromList([
        for (var i = 0; i < count; i++)
          (AppWave.smoothing + AppWave.smoothingStep * i).inMicroseconds / 1e6,
      ]);

  final Float64List _values;

  /// Each value's time constant, in seconds.
  final Float64List _tau;

  /// The loudness of each half-wave, seed side first.
  Float64List get values => _values;

  /// Loudness at which the swell equals the rest shape:
  /// (AppWave.restScale − AppWave.quietScale) / (1 − AppWave.quietScale) = 4/7.
  static double get restLoudness =>
      (AppWave.restScale - AppWave.quietScale) / (1 - AppWave.quietScale);

  /// clamp((dbfs − quietDbfs) / (loudDbfs − quietDbfs), 0, 1); null →
  /// [restLoudness].
  static double loudness(double? dbfs) => dbfs == null
      ? restLoudness
      : ((dbfs - AppWave.quietDbfs) / (AppWave.loudDbfs - AppWave.quietDbfs))
            .clamp(0.0, 1.0);

  /// values[i] += (target − values[i]) · (1 − exp(−dt / τ_i)),
  /// τ_i = AppWave.smoothing + i · AppWave.smoothingStep; then notifies once.
  void advance(Duration dt, double target) {
    final seconds = dt.inMicroseconds / 1e6;
    for (var i = 0; i < _values.length; i++) {
      _values[i] += (target - _values[i]) * (1 - math.exp(-seconds / _tau[i]));
    }
    notifyListeners();
  }

  /// Every value back to [restLoudness], without notifying.
  void reset() => _values.fillRange(0, _values.length, restLoudness);

  /// scales[i] = lerp(AppWave.restScale, quietScale + (1 − quietScale) ·
  /// values[i], motion).
  void scalesInto(Float64List scales, double motion) {
    for (var i = 0; i < _values.length; i++) {
      final swell = AppWave.quietScale + (1 - AppWave.quietScale) * _values[i];
      scales[i] = AppWave.restScale + (swell - AppWave.restScale) * motion;
    }
  }
}
