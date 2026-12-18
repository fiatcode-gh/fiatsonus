import 'dart:io';

import 'package:fiatsonus_engine/src/soundscapes/city/city_recipe.dart';
import 'package:test/test.dart';

String _doc() =>
    File('../../docs/procedural-ambient-sound-engine-design.md')
        .readAsStringSync();

/// The design doc's text from `## Soundscape: distant city / traffic` up to
/// the next `## ` heading.
String _section() {
  final doc = _doc();
  final start = doc.indexOf('## Soundscape: distant city / traffic');
  if (start < 0) fail('no city section in the design doc');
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

  test('params table names and defaults equal CityRecipe.params', () {
    final rows = _rows(section, '| Param | Default | Maps to |');
    expect(
      [for (final r in rows) r[0]],
      [for (final p in CityRecipe.params) p.label],
    );
    expect(
      [for (final r in rows) double.parse(r[1])],
      [for (final p in CityRecipe.params) p.defaultValue],
    );
  });

  test('layer table has exactly the built layers', () {
    expect(
      [for (final r in layers) r[0]],
      ['Rumble', 'Hum', 'Car pass-by', 'Motorbike', 'Bus/truck', 'Placement'],
    );
  });

  test('layer rows state the tunable constants', () {
    expect(
      _row(layers, 'Rumble'),
      contains('Rumble gain ${CityRecipe.rumbleGain}'),
    );
    final hum = _row(layers, 'Hum');
    expect(hum, contains('Hum gain ${CityRecipe.humGain}'));
    expect(hum, contains('depth ${CityRecipe.humWalkDepth}'));
    final car = _row(layers, 'Car pass-by');
    expect(car, contains('Tire gain ${CityRecipe.tireGain}'));
    expect(car, contains('Q ${CityRecipe.tireMinQ}–${CityRecipe.tireMaxQ}'));
    expect(car, contains('Engine gain ${CityRecipe.engineGain}'));
    expect(
      _row(layers, 'Motorbike'),
      contains('× ${CityRecipe.engineBoost[CityVehicleType.motorbike.index]}'),
    );
    final placement = _row(layers, 'Placement');
    expect(placement, contains('±${CityRecipe.panWidth}'));
    expect(placement, contains('${CityRecipe.vehicleSlots} slots'));
  });

  test('the section states the output trim', () {
    expect(section, contains('Output trim ${CityRecipe.outputTrim}'));
  });

  test('horns are parked outside the section', () {
    expect(section, isNot(contains('Horn')));
    expect(_doc(), contains('\n## Horns (parked)\n'));
  });

  test('the air-brake hiss is parked outside the section', () {
    expect(section.toLowerCase(), isNot(contains('hiss')));
    expect(_doc(), contains('\n## Air-brake hiss (parked)\n'));
  });
}
