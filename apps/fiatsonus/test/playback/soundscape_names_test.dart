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

  test('every catalog soundscape has a description', () {
    for (final id in soundscapeIds) {
      expect(soundscapeDescription(id), isNotEmpty, reason: id);
    }
  });

  test('each soundscape is described exactly as approved', () {
    expect(
      soundscapeDescription('waterfall'),
      'Falling water and a plunge pool',
    );
    expect(soundscapeDescription('ocean'), 'Waves breaking on a pebble beach');
    expect(soundscapeDescription('stream'), 'A brook running over stones');
    expect(
      soundscapeDescription('forest'),
      'Crickets and leaves in a night forest',
    );
    expect(soundscapeDescription('city'), 'A distant city at night');
  });

  test('an unknown id has no description', () {
    expect(soundscapeDescription('nowhere'), '');
  });
}
