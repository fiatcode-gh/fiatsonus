import 'dart:math' as math;

import 'package:fiatsonus_engine/src/soundscapes/common/bubble.dart';
import 'package:test/test.dart';

void main() {
  group('Bubble.damping', () {
    test('follows van den Doel at 1 kHz', () {
      expect(Bubble.damping(1000), closeTo(87.129, 0.001));
    });

    test('clamps the pitch to 20..20000 Hz', () {
      expect(Bubble.damping(5), Bubble.damping(20));
      expect(Bubble.damping(1e6), Bubble.damping(20000));
      expect(Bubble.damping(double.nan), Bubble.damping(20));
      expect(Bubble.damping(20).isFinite, isTrue);
      expect(Bubble.damping(20000).isFinite, isTrue);
    });
  });

  group('Bubble.seconds', () {
    test('is the time the decay takes to reach the -80 dB floor', () {
      final s = Bubble.seconds(1000, 1, 1);
      expect(s, closeTo(math.log(1e4) / Bubble.damping(1000), 1e-12));
      expect(s, closeTo(0.10571, 1e-4));
    });

    test('divides the damping by the scale', () {
      expect(Bubble.seconds(1000, 0.7, 1), closeTo(0.15101, 1e-4));
    });

    test('is capped at maxSeconds', () {
      expect(Bubble.seconds(500, 1, 0.15), 0.15);
    });
  });
}
