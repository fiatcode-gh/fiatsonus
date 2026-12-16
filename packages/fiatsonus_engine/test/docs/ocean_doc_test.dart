import 'dart:io';

import 'package:fiatsonus_engine/src/soundscapes/ocean/ocean_recipe.dart';
import 'package:test/test.dart';

/// The design doc's text from `## Soundscape: ocean` up to the next `## `
/// heading.
String _section() {
  final doc = File('../../docs/procedural-ambient-sound-engine-design.md')
      .readAsStringSync();
  final start = doc.indexOf('## Soundscape: ocean');
  if (start < 0) fail('no ocean section in the design doc');
  final next = doc.indexOf('\n## ', start + 1);
  return doc.substring(start, next < 0 ? doc.length : next);
}

List<String> _cells(String row) => [
  for (final c in row.trim().split('|').skip(1).toList()..removeLast())
    c.trim(),
];

/// Table rows after [header], until the first line that is not a row.
List<List<String>> _rows(String section, String header) {
  final lines = section.split('\n');
  final at = lines.indexWhere((l) => l.trim().startsWith(header));
  if (at < 0) fail('no table with header "$header"');
  return [
    for (final l in lines.skip(at + 2).takeWhile((l) => l.startsWith('|')))
      _cells(l),
  ];
}

/// Row [name] of [rows], its cells joined.
String _row(List<List<String>> rows, String name) => rows
    .singleWhere((r) => r[0] == name, orElse: () => fail('no row $name'))
    .join(' | ');

void main() {
  final section = _section();

  test('params table names and defaults equal OceanRecipe.params', () {
    final rows = _rows(section, '| Param | Default | Maps to |');
    expect(
      [for (final r in rows) r[0]],
      [for (final p in OceanRecipe.params) p.label],
    );
    expect(
      [for (final r in rows) double.parse(r[1])],
      [for (final p in OceanRecipe.params) p.defaultValue],
    );
  });

  test('phase table states the wave and thump gains', () {
    final rows = _rows(section, '| Phase | Length | Recipe |');
    final breakRow = _row(rows, 'Break');
    expect(breakRow, contains('Wave gain ${OceanRecipe.waveGain}'));
    expect(breakRow, contains('Thump gain ${OceanRecipe.thumpGain}'));
    expect(breakRow, contains('Foam break ${OceanRecipe.foamBreak}'));
    expect(breakRow, contains('Rough depth ${OceanRecipe.roughDepth}'));
  });

  test('phase table states the wash constants', () {
    final washRow = _row(_rows(section, '| Phase | Length | Recipe |'), 'Wash');
    expect(washRow, contains('Backwash level ${OceanRecipe.backwashLevel}'));
    expect(washRow, contains('Wash pink end ${OceanRecipe.washPinkEnd}'));
  });

  test('layer table states the far surf gain and the pebble weights', () {
    final rows = _rows(section, '| Layer | Recipe |');
    expect(
      _row(rows, 'Far surf'),
      contains('Far surf gain ${OceanRecipe.farSurfGain}'),
    );
    final pebble = _row(rows, 'Pebble drag');
    expect(pebble, contains('uprush weight ${OceanRecipe.pebbleUprushWeight}'));
    expect(
      pebble,
      contains('backwash weight ${OceanRecipe.pebbleBackwashWeight}'),
    );
  });

  test('section states the spill share', () {
    expect(section, contains('Spill share ${OceanRecipe.spillShare}'));
  });

  test('layer table states the tunable constants', () {
    final rows = _rows(section, '| Layer | Recipe |');
    expect(
      _row(rows, 'Swell bed'),
      contains('Swell gain ${OceanRecipe.swellGain}'),
    );
    expect(_row(rows, 'Foam'), contains('Foam gain ${OceanRecipe.foamGain}'));
    expect(
      _row(rows, 'Pebble drag'),
      contains('Pebble gain ${OceanRecipe.pebbleGain}'),
    );
    expect(_row(rows, 'Wind'), contains('Wind gain ${OceanRecipe.windGain}'));
    expect(
      _row(rows, 'Distance stage'),
      contains('wet ${OceanRecipe.wetGain}'),
    );
    expect(
      _row(rows, 'Output'),
      contains('Output trim ${OceanRecipe.outputTrim}'),
    );
  });

  test('foam row describes the sine bubble', () {
    final foam = _row(_rows(section, '| Layer | Recipe |'), 'Foam');
    expect(foam, contains('sine'));
    expect(
      foam,
      contains(
        '${OceanRecipe.bubbleMinHz.toInt()}–'
        '${OceanRecipe.bubbleMaxHz.toInt()} Hz',
      ),
    );
  });

  test('acceptance list is the source list plus the sound pass lines', () {
    final acceptance = section.substring(section.indexOf('**Acceptance**'));
    final prefix = RegExp(r'^- \[[ x]\] ');
    expect(
      [
        for (final l in acceptance.split('\n'))
          if (prefix.hasMatch(l)) l.replaceFirst(prefix, ''),
      ],
      [
        'After 10 minutes, a listener cannot predict when the next wave will '
            'come.',
        'Each wave has an audible build, break, and wash.',
        'Foam fizz sounds like bubbles, not like radio static.',
        'After the uprush the water audibly draws back, and it does not '
            'sound like a second wave.',
        'The end of the wash is a thin hiss, not static.',
        'No thunder; no boiling under the break.',
        'Between waves there is a far sea, not silence and not a steady hiss.',
      ],
    );
  });
}
