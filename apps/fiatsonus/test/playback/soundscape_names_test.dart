import 'package:fiatsonus/src/playback/soundscape_names.dart';
import 'package:fiatsonus_engine/fiatsonus_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every catalog soundscape has its own name', () {
    for (final id in soundscapeIds) {
      final name = soundscapeName(id);
      expect(name, isNotEmpty, reason: id);
      expect(name, isNot(id), reason: '$id has no entry');
    }
  });

  test('waterfall is named Waterfall', () {
    expect(soundscapeName('waterfall'), 'Waterfall');
  });

  test('ocean is named Ocean', () {
    expect(soundscapeName('ocean'), 'Ocean');
  });

  test('stream is named Stream', () {
    expect(soundscapeName('stream'), 'Stream');
  });

  test('forest is named Forest', () {
    expect(soundscapeName('forest'), 'Forest');
  });

  test('city is named City', () {
    expect(soundscapeName('city'), 'City');
  });

  test('an unknown id names itself', () {
    expect(soundscapeName('nowhere'), 'nowhere');
  });
}
