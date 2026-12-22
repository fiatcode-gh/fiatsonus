import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fiatsonus/src/engine/level_meter.dart';
import 'package:flutter_test/flutter_test.dart';

/// A stereo interleaved chunk of [frames] frames, [left] and [right] constant.
Int16List _chunk(int frames, int left, int right) {
  final chunk = Int16List(frames * 2);
  for (var i = 0; i < frames; i++) {
    chunk[2 * i] = left;
    chunk[2 * i + 1] = right;
  }
  return chunk;
}

double _dbfs(double amplitude) => 20 * math.log(amplitude / 32768) / math.ln10;

void main() {
  late List<double> levels;
  LevelMeter meter(int sampleRate) =>
      LevelMeter(sampleRate: sampleRate, onLevel: levels.add);

  setUp(() => levels = []);

  test('is off by default', () {
    final m = meter(16000);
    expect(m.on, isFalse);
    for (var i = 0; i < 10; i++) {
      m.add(_chunk(2048, 3277, 3277));
    }
    expect(levels, isEmpty);
  });

  test('reports the RMS level once the window is full', () {
    final m = meter(16000)..on = true;
    m.add(_chunk(2048, 3277, 3277));
    expect(levels, isEmpty);
    m.add(_chunk(2048, 3277, 3277));
    expect(levels, hasLength(1));
    expect(levels.single, closeTo(_dbfs(3277), 1e-9));
    expect(levels.single, closeTo(-20.0, 0.01));
  });

  test('both channels count equally', () {
    final m = meter(16000)..on = true;
    m
      ..add(_chunk(2048, 3277, 0))
      ..add(_chunk(2048, 3277, 0));
    expect(levels.single, closeTo(-23.01, 0.01));
  });

  test('silence is the floor', () {
    final m = meter(16000)..on = true;
    m
      ..add(_chunk(2048, 0, 0))
      ..add(_chunk(2048, 0, 0));
    expect(levels.single, kLevelFloorDbfs);
  });

  test('a full-scale square wave is near 0 dBFS', () {
    final m = meter(16000)..on = true;
    final chunk = Int16List(2048 * 2);
    for (var i = 0; i < chunk.length; i++) {
      chunk[i] = i.isEven ? 32767 : -32767;
    }
    m
      ..add(chunk)
      ..add(chunk);
    expect(levels.single, greaterThan(-0.01));
    expect(levels.single, lessThanOrEqualTo(0));
  });

  test('switching off and on drops the partial window', () {
    final m = meter(16000)..on = true;
    m
      ..add(_chunk(2048, 32767, 32767))
      ..on = false
      ..on = true
      ..add(_chunk(2048, 0, 0))
      ..add(_chunk(2048, 0, 0));
    expect(levels, [kLevelFloorDbfs]);
  });

  test('one level per window of whole chunks at 16 kHz', () {
    final m = meter(16000)..on = true;
    for (var i = 0; i < 10; i++) {
      m.add(_chunk(2048, 1000, 1000));
    }
    expect(levels, hasLength(5));
  });

  test('one level every 6 chunks of 2048 frames at 48 kHz', () {
    final m = meter(48000)..on = true;
    final callsAfter = <int>[];
    for (var i = 1; i <= 18; i++) {
      final before = levels.length;
      m.add(_chunk(2048, 1000, 1000));
      if (levels.length > before) callsAfter.add(i);
    }
    expect(callsAfter, [6, 12, 18]);
  });

  test('a short chunk counts its own frames', () {
    final m = meter(16000)..on = true;
    for (var i = 0; i < 3; i++) {
      m.add(_chunk(1000, 1000, 1000));
    }
    expect(levels, isEmpty);
    m.add(_chunk(1000, 1000, 1000));
    expect(levels, hasLength(1));
  });
}
