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
          fixture: 'main_screen.xml',
        ),
        '[636,1500][684,1548]',
      );
    });

    test('with a package, skips nodes of other packages', () async {
      expect(
        await _stdout(
          'ui_node_bounds Play dev.fiatcode.fiatsonus',
          fixture: 'main_screen.xml',
        ),
        '[444,1700][636,1892]',
      );
    });

    test('prints nothing for a package without the node', () async {
      expect(
        await _stdout(
          'ui_node_bounds Play com.example.other',
          fixture: 'main_screen.xml',
        ),
        '',
      );
    });

    test('prints nothing for an unknown label', () async {
      expect(
        await _stdout('ui_node_bounds nowhere', fixture: 'main_screen.xml'),
        '',
      );
    });
  });

  group('ui_sheet_for', () {
    for (final (label, expected) in [
      ('timer-30', 'openTimer'),
      ('param-height', 'openAdjust'),
      ('resetParams', 'openAdjust'),
      ('soundscape-city', ''),
      ('Play', ''),
    ]) {
      test("$label prints '$expected'", () async {
        expect(await _stdout('ui_sheet_for $label'), expected);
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
