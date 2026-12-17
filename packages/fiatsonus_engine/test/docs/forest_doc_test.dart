import 'dart:io';

import 'package:fiatsonus_engine/src/soundscapes/forest/forest_recipe.dart';
import 'package:test/test.dart';

String _doc() =>
    File('../../docs/procedural-ambient-sound-engine-design.md')
        .readAsStringSync();

/// The design doc's text from `## Soundscape: night insects / forest` up to
/// the next `## ` heading.
String _section() {
  final doc = _doc();
  final start = doc.indexOf('## Soundscape: night insects / forest');
  if (start < 0) fail('no forest section in the design doc');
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
  final layers = _rows(section, '| Layer | Recipe | Notes |');

  test('params table names and defaults equal ForestRecipe.params', () {
    final rows = _rows(section, '| Param | Default | Maps to |');
    expect(
      [for (final r in rows) r[0]],
      [for (final p in ForestRecipe.params) p.label],
    );
    expect(
      [for (final r in rows) double.parse(r[1])],
      [for (final p in ForestRecipe.params) p.defaultValue],
    );
  });

  test('layer table has exactly the built layers', () {
    expect(
      [for (final r in layers) r[0]],
      ['Air', 'Leaves', 'Rustle', 'Crickets', 'Katydids', 'Placement'],
    );
  });

  test('layer rows state the tunable constants', () {
    expect(_row(layers, 'Air'), contains('Air gain ${ForestRecipe.airGain}'));
    final leaves = _row(layers, 'Leaves');
    expect(leaves, contains('Leaves gain ${ForestRecipe.leavesGain}'));
    expect(
      leaves,
      contains(
        '${ForestRecipe.leavesLowHz.toInt()}–'
        '${ForestRecipe.leavesHighHz.toInt()} Hz',
      ),
    );
    expect(leaves, contains('Q ${ForestRecipe.leavesQ}'));
    expect(
      _row(layers, 'Rustle'),
      contains('Rustle gain ${ForestRecipe.rustleGain}'),
    );
    final crickets = _row(layers, 'Crickets');
    expect(crickets, contains('Cricket gain ${ForestRecipe.cricketGain}'));
    expect(crickets, contains('noise share ${ForestRecipe.cricketNoiseShare}'));
    expect(
      _row(layers, 'Katydids'),
      contains('Katydid gain ${ForestRecipe.katydidGain}'),
    );
    final placement = _row(layers, 'Placement');
    expect(placement, contains('±${ForestRecipe.panWidth}'));
    expect(placement, contains('floor ${ForestRecipe.spotFloor}'));
  });

  test('the section states the output trim', () {
    expect(section, contains('Output trim ${ForestRecipe.outputTrim}'));
  });

  test('frogs are parked outside the section', () {
    expect(section, isNot(contains('Frogs')));
    expect(_doc(), contains('\n## Frogs (parked)\n'));
  });
}
