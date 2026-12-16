import 'dart:io';

import 'package:fiatsonus_engine/src/soundscapes/stream/stream_recipe.dart';
import 'package:test/test.dart';

/// The design doc's text from `## Soundscape: stream / creek` up to the next
/// `## ` heading.
String _section() {
  final doc = File('../../docs/procedural-ambient-sound-engine-design.md')
      .readAsStringSync();
  final start = doc.indexOf('## Soundscape: stream / creek');
  if (start < 0) fail('no stream section in the design doc');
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

  test('params table names and defaults equal StreamRecipe.params', () {
    final rows = _rows(section, '| Param | Default | Maps to |');
    expect(
      [for (final r in rows) r[0]],
      [for (final p in StreamRecipe.params) p.label],
    );
    expect(
      [for (final r in rows) double.parse(r[1])],
      [for (final p in StreamRecipe.params) p.defaultValue],
    );
  });

  test('layer table states the tunable constants', () {
    expect(
      _row(layers, 'Gurgle'),
      contains('Bubble gain ${StreamRecipe.bubbleGain}'),
    );
    expect(
      _row(layers, 'Rush'),
      contains('Rush gain ${StreamRecipe.rushGain}'),
    );
    expect(
      _row(layers, 'Plops'),
      contains('Plop gain ${StreamRecipe.plopGain}'),
    );
    expect(
      _row(layers, 'Distance stage'),
      contains('wet ${StreamRecipe.wetGain}'),
    );
    expect(
      _row(layers, 'Output'),
      contains('Output trim ${StreamRecipe.outputTrim}'),
    );
  });

  test('gurgle row describes the sine bubble and its centres', () {
    final gurgle = _row(layers, 'Gurgle');
    expect(gurgle, contains('sine'));
    expect(
      gurgle,
      contains(
        '${StreamRecipe.bubbleMinHz.toInt()}–'
        '${StreamRecipe.bubbleMaxHz.toInt()} Hz',
      ),
    );
  });

  test('gurgle and placement rows describe Poisson timing and free pitch '
      'per bubble, with no pitch runs', () {
    final gurgle = _row(layers, 'Gurgle');
    final placement = _row(layers, 'Placement');
    expect(gurgle, contains('Poisson'));
    expect(gurgle, contains('−13 % to +15 %'));
    expect(gurgle, contains('no pitch runs'));
    expect(gurgle, isNot(contains("spot's pitch run")));
    expect(placement, isNot(contains('pitch run')));
    for (final row in [gurgle, placement]) {
      expect(row, isNot(contains('free share')));
      expect(row, isNot(contains('Regularity')));
      expect(row, isNot(contains('as before')));
    }
  });

  test('acceptance list is the source four lines plus the three new ones', () {
    final acceptance = section.substring(section.indexOf('**Acceptance**'));
    final prefix = RegExp(r'^- \[[ x]\] ');
    expect(
      [
        for (final l in acceptance.split('\n'))
          if (prefix.hasMatch(l)) l.replaceFirst(prefix, ''),
      ],
      [
        'No single bubble sounds like a bird or a whistle at any setting.',
        'At Flow 0.1 you hear separate bubbles. At Flow 1.0 they blend into a '
            'busy flow.',
        'Moving Size from 0 to 1 sounds like a brook turning into a river, not '
            'a pitch shift.',
        'With headphones you can point to where the stream is loud and where '
            'it is quiet.',
        'It does not sound like boiling water, a dripping tap, a metronome, '
            'static or a waterfall.',
        'No cracks or snaps.',
        'No audible repeat in the 10-minute file.',
      ],
    );
  });
}
