import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';

/// The number of half-waves the seed wave has.
const int _halfWaves = 11;

/// The hero's seed wave: a seed and a wave that grows from it, drawn after
/// the kit's construction (it is not the logo). While [playing] its swells
/// flow outward from the seed, taller and faster as the smoothed [level]
/// rises; still otherwise, under reduced motion and while its ticker is muted.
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
  /// A longer frame gap (a muted ticker or a paused app resuming) continues
  /// the flow where it stopped instead of jumping.
  static const Duration _maxStep = Duration(milliseconds: 100);

  late final AnimationController _settle = AnimationController(
    vsync: this,
    duration: AppMotion.settle,
  );
  late final Ticker _ticker = createTicker(_tick);
  final SeedWaveFlow _flow = SeedWaveFlow();
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    _settle.addStatusListener((status) {
      if (status == AnimationStatus.dismissed && _ticker.isActive) {
        _ticker.stop();
      }
    });
  }

  void _tick(Duration elapsed) {
    var dt = elapsed - _last;
    _last = elapsed;
    if (dt > _maxStep) dt = _maxStep;
    _flow.advance(
      dt,
      SeedWaveFlow.loudnessOf(widget.level.value),
      motion: Curves.easeInOut.transform(_settle.value),
    );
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
      _flow.reset();
      _settle.value = widget.playing ? 1 : 0;
    } else if (widget.playing) {
      _settle.forward();
      if (!_ticker.isActive) {
        _flow.reset();
        _last = Duration.zero;
        _ticker.start();
      }
    } else {
      // The ticker keeps the flow easing out and stops once [_settle] is
      // dismissed.
      _settle.reverse();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _settle.dispose();
    _flow.dispose();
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
            repaint: Listenable.merge([_settle, _flow]),
            settle: _settle,
            flow: _flow,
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
    required this.flow,
    required this.color,
    required this.reducedMotion,
  }) : super(repaint: repaint);

  final Animation<double> settle;
  final SeedWaveFlow flow;
  final Color color;
  final bool reducedMotion;

  final Path _path = Path();
  final Paint _paint = Paint();
  SeedWaveGeometry? _geometry;

  @override
  void paint(Canvas canvas, Size size) {
    final t = Curves.easeInOut.transform(settle.value);
    final geometry = _geometry?.size == size
        ? _geometry!
        : (_geometry = SeedWaveGeometry(size));
    final motion = reducedMotion ? 0.0 : t;
    geometry.outline(_path, scale: flow.scale(motion), phase: flow.phase);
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

/// The wave's shape in a box: the seed, the rest reach along the wave and
/// the stroke, sampled once per size.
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
    // The rest peak height at [a] half-waves along the wave: the kit's 4.8→22
    // ratio and 1.4 power, continuous so a crest does not jump in height.
    double reachAt(double a) {
      final u = ((a - 0.5) / (_halfWaves - 1)).clamp(0.0, 1.0);
      return amax * (0.218 + 0.782 * math.pow(u, 1.4));
    }

    amplitudes = List<double>.unmodifiable([
      for (var i = 0; i < _halfWaves; i++) reachAt(i + 0.5),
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
    _angle = Float64List(count);
    _reach = Float64List(count);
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
      final a = i + s;
      // The taper: the wave leaves the seed on its centre line at every
      // phase and reaches full height half a half-wave out.
      final c = (a / 0.5).clamp(0.0, 1.0);
      _xs[k] = x;
      _angle[k] = math.pi * a;
      _reach[k] = reachAt(a) * c * c * (3 - 2 * c);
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

  /// Rest peak height at each half-wave's centre, seed side first.
  late final List<double> amplitudes;

  late final double _mid;
  late final double _strokeMax;
  late final double _span;
  late final Rect _seed;
  late final Float64List _xs;

  /// π times each sample's position along the wave, in half-waves.
  late final Float64List _angle;

  /// Each sample's rest reach from the centre line.
  late final Float64List _reach;
  late final Float64List _half;
  late final Float64List _ys;
  late final Float64List _nx;
  late final Float64List _ny;

  /// Centreline samples (at most size.width / 2 + 1).
  int get sampleCount => _xs.length;

  /// Stroke width at [t] in 0..1 along the wave.
  double strokeAt(double t) => _strokeMax * (0.3 + 0.7 * math.min(t / 0.28, 1));

  /// Resets [into] to the filled outline (seed and wave) for swell [scale]
  /// (1 is the full construction) with the swells moved [phase] half-waves
  /// outward from the seed.
  void outline(Path into, {required double scale, required double phase}) {
    into.reset();
    final count = _xs.length;
    final last = count - 1;
    final shift = math.pi * phase;
    // Even half-waves bulge up (towards smaller y) at phase 0; crests sit at
    // phase + 0.5 + 2m half-waves along, so a growing phase moves them out.
    for (var k = 0; k < count; k++) {
      _ys[k] = _mid - scale * _reach[k] * math.sin(_angle[k] - shift);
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

/// The wave's response to the output level: one smoothed loudness, and the
/// phase by which it moves the swells outward.
final class SeedWaveFlow extends ChangeNotifier {
  /// Starts at [restLoudness] and phase 0.
  SeedWaveFlow();

  double _loudness = restLoudness;
  double _phase = 0;

  /// The smoothed loudness, 0 (quiet) to 1 (loud).
  double get loudness => _loudness;

  /// How far the swells have flowed from the seed, in half-waves since
  /// creation; it never decreases.
  double get phase => _phase;

  /// The loudness whose swell is the rest shape:
  /// (restScale − quietScale) / (1 − quietScale) = 11/17.
  static double get restLoudness =>
      (AppWave.restScale - AppWave.quietScale) / (1 - AppWave.quietScale);

  /// clamp((dbfs − quietDbfs) / (loudDbfs − quietDbfs), 0, 1); null →
  /// [restLoudness].
  static double loudnessOf(double? dbfs) => dbfs == null
      ? restLoudness
      : ((dbfs - AppWave.quietDbfs) / (AppWave.loudDbfs - AppWave.quietDbfs))
            .clamp(0.0, 1.0);

  /// quietScale + (1 − quietScale) · loudness.
  static double swellAt(double loudness) =>
      AppWave.quietScale + (1 - AppWave.quietScale) * loudness;

  /// quietSpeed + (loudSpeed − quietSpeed) · loudness, in half-waves per
  /// second.
  static double speedAt(double loudness) =>
      AppWave.quietSpeed + (AppWave.loudSpeed - AppWave.quietSpeed) * loudness;

  /// Moves the loudness towards [target] over [dt] (time constant
  /// AppWave.smoothing) and the phase by [motion] times the speed integrated
  /// over the same step, exactly; then notifies once.
  void advance(Duration dt, double target, {required double motion}) {
    final seconds = dt.inMicroseconds / 1e6;
    final tau = AppWave.smoothing.inMicroseconds / 1e6;
    final k = 1 - math.exp(-seconds / tau);
    // The exact integral of the loudness over the step.
    final area = target * seconds + (_loudness - target) * tau * k;
    _phase +=
        motion *
        (AppWave.quietSpeed * seconds +
            (AppWave.loudSpeed - AppWave.quietSpeed) * area);
    _loudness += (target - _loudness) * k;
    notifyListeners();
  }

  /// Loudness back to [restLoudness], phase kept, no notification.
  void reset() => _loudness = restLoudness;

  /// lerp(restScale, swellAt(loudness), motion).
  double scale(double motion) =>
      AppWave.restScale + (swellAt(_loudness) - AppWave.restScale) * motion;
}
