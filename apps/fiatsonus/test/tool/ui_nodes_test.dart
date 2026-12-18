import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Runs `<command>` after sourcing `tool/device/common.sh`, with the
/// fixture dump [fixture] (under `test/tool/fixtures/`) on stdin, from the
/// package root like the device scripts. None of these functions touches a
/// device.
Future<ProcessResult> _common(String command, {String? fixture}) =>
    Process.run('bash', [
      '-c',
      '. tool/device/common.sh; $command'
          '${fixture == null ? '' : ' < test/tool/fixtures/$fixture'}',
    ]);

Future<String> _stdout(String command, {String? fixture}) async {
  final result = await _common(command, fixture: fixture);
  expect(result.stderr, '', reason: command);
  expect(result.exitCode, 0, reason: command);
  return (result.stdout as String).trim();
}

void main() {
  group('ui_node_bounds', () {
    test('prints the bounds of the node with the label', () async {
      expect(
        await _stdout(
          'ui_node_bounds soundscape-city',
          fixture: 'picker_start.xml',
        ),
        '[1011,374][1036,506]',
      );
    });

    test('with a package, skips nodes of other packages', () async {
      expect(
        await _stdout(
          'ui_node_bounds Play dev.fiatcode.fiatsonus',
          fixture: 'picker_start.xml',
        ),
        '[44,1900][1036,2032]',
      );
    });

    test('prints nothing for a package without the node', () async {
      expect(
        await _stdout(
          'ui_node_bounds Play com.example.other',
          fixture: 'picker_start.xml',
        ),
        '',
      );
    });

    test('prints nothing for an unknown label', () async {
      expect(
        await _stdout('ui_node_bounds nowhere', fixture: 'picker_start.xml'),
        '',
      );
    });
  });

  group('ui_row_reveal', () {
    for (final (label, fixture, expected) in [
      ('soundscape-city', 'picker_start.xml', 'end 440'),
      ('soundscape-city', 'picker_end.xml', 'none'),
      ('soundscape-city', 'picker_absent.xml', 'unknown 440'),
      ('soundscape-city', 'picker_none.xml', 'norow'),
      ('soundscape-waterfall', 'picker_start.xml', 'none'),
      ('soundscape-waterfall', 'picker_end.xml', 'start 440'),
    ]) {
      test('$label on $fixture prints $expected', () async {
        expect(
          await _stdout('ui_row_reveal $label 1080', fixture: fixture),
          expected,
        );
      });
    }
  });

  group('soundscape_title', () {
    test('city is City', () async {
      expect(await _stdout('soundscape_title city'), 'City');
    });

    test('an unknown id exits 1', () async {
      final result = await _common('soundscape_title nope');
      expect(result.exitCode, 1);
      expect(result.stderr, contains('no title for soundscape nope'));
    });
  });
}
