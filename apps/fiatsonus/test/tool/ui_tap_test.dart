import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// A fake `adb` for `tool/device/ui_tap.sh`: `uiautomator dump` prints the
/// fixture named by the first line of `$FAKE_ADB_DIR/screens` (the line is
/// removed unless it is the last, which then repeats); taps and BACK are
/// appended to `$FAKE_ADB_DIR/log`.
const _fakeAdb = r'''#!/usr/bin/env bash
set -euo pipefail
if [ "${1:-}" = -s ]; then shift 2; fi
case "${1:-}" in
  get-state) echo device; exit 0 ;;
  shell) shift ;;
  *) echo "fake adb: unexpected $*" >&2; exit 1 ;;
esac
args="$*"
screens=$FAKE_ADB_DIR/screens
case $args in
  *'uiautomator dump'*)
    next=$(head -n 1 "$screens")
    if [ "$(wc -l <"$screens")" -gt 1 ]; then
      tail -n +2 "$screens" >"$screens.next" && mv "$screens.next" "$screens"
    fi
    cat "test/tool/fixtures/$next.xml"
    ;;
  'input tap '*) echo "tap ${args#input tap }" >>"$FAKE_ADB_DIR/log" ;;
  'input keyevent KEYCODE_BACK') echo back >>"$FAKE_ADB_DIR/log" ;;
  *) echo "fake adb: unexpected shell $args" >&2; exit 1 ;;
esac
''';

late Directory _dir;

/// Runs `ui_tap.sh <args>` against the fake `adb`, which shows [screens]
/// (fixture names) one dump after another.
Future<ProcessResult> _uiTap(List<String> args, List<String> screens) {
  File('${_dir.path}/screens').writeAsStringSync('${screens.join('\n')}\n');
  return Process.run(
    'bash',
    ['tool/device/ui_tap.sh', ...args],
    environment: {
      'PATH': '${_dir.path}:${Platform.environment['PATH']}',
      'FIATSONUS_UI_SETTLE_S': '0',
      'FAKE_ADB_DIR': _dir.path,
    },
  );
}

List<String> _log() {
  final log = File('${_dir.path}/log');
  return log.existsSync() ? log.readAsLinesSync() : [];
}

/// The `tap X Y` line for the node with resource-id [id] in [fixture], at
/// [fraction] of its width and its vertical centre.
String _tapAt(String fixture, String id, {double fraction = 0.5}) {
  final xml = File('test/tool/fixtures/$fixture.xml').readAsStringSync();
  final m = RegExp(
    'resource-id="$id"[^>]* bounds="\\[(\\d+),(\\d+)\\]\\[(\\d+),(\\d+)\\]"',
  ).firstMatch(xml)!;
  final [x1, y1, x2, y2] = [for (var i = 1; i <= 4; i++) int.parse(m[i]!)];
  return 'tap ${(x1 + fraction * (x2 - x1)).truncate()} ${(y1 + y2) ~/ 2}';
}

void main() {
  setUp(() {
    _dir = Directory.systemTemp.createTempSync('fiatsonus_ui_tap');
    final adb = File('${_dir.path}/adb')..writeAsStringSync(_fakeAdb);
    Process.runSync('chmod', ['+x', adb.path]);
  });

  tearDown(() => _dir.deleteSync(recursive: true));

  test(
    'a slider opens the Adjust sheet, is tapped, then BACK closes it',
    () async {
      final result = await _uiTap(
        ['--x', '0.9', 'param-height'],
        ['main_screen', 'sheet_adjust', 'sheet_adjust', 'main_screen'],
      );
      expect(result.exitCode, 0, reason: '${result.stderr}');
      expect(_log(), [
        _tapAt('main_screen', 'openAdjust'),
        _tapAt('sheet_adjust', 'param-height', fraction: 0.9),
        'back',
      ]);
    },
  );

  test('a timer choice opens the Timer sheet, which closes itself', () async {
    final result = await _uiTap(
      ['timer-30'],
      ['main_screen', 'sheet_timer', 'main_screen'],
    );
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(_log(), [
      _tapAt('main_screen', 'openTimer'),
      _tapAt('sheet_timer', 'timer-30'),
    ]);
  });

  test('resetParams opens the Adjust sheet and closes it with BACK', () async {
    final result = await _uiTap(
      ['resetParams'],
      ['main_screen', 'sheet_adjust', 'sheet_adjust', 'main_screen'],
    );
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(_log(), [
      _tapAt('main_screen', 'openAdjust'),
      _tapAt('sheet_adjust', 'resetParams'),
      'back',
    ]);
  });

  test('a main-screen label in a package is tapped once, in place', () async {
    final result = await _uiTap(
      ['Play', 'dev.fiatcode.fiatsonus'],
      ['main_screen'],
    );
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(_log(), [_tapAt('main_screen', 'playStop')]);
  });

  test('a sheet ui_tap did not open is left open', () async {
    final result = await _uiTap(['timer-30'], ['sheet_timer']);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(_log(), [_tapAt('sheet_timer', 'timer-30')]);
  });

  test('an opened sheet that never closes exits 3 after one BACK', () async {
    final result = await _uiTap(
      ['param-height'],
      ['main_screen', 'sheet_adjust'],
    );
    expect(result.exitCode, 3);
    expect(result.stderr, contains('the openAdjust sheet did not close'));
    expect(_log(), [
      _tapAt('main_screen', 'openAdjust'),
      _tapAt('sheet_adjust', 'param-height'),
      'back',
    ]);
  });

  test('an unknown label exits 2 without a tap', () async {
    final result = await _uiTap(['nowhere'], ['main_screen']);
    expect(result.exitCode, 2);
    expect(result.stderr, contains("no node labelled 'nowhere'"));
    expect(_log(), isEmpty);
  });

  test(
    'a sheet label without its control on screen exits 2 without a tap',
    () async {
      final result = await _uiTap(['timer-30'], ['sheet_adjust']);
      expect(result.exitCode, 2);
      expect(result.stderr, contains("no node labelled 'timer-30'"));
      expect(_log(), isEmpty);
    },
  );

  test(
    'a label absent from the sheet it opened exits 2 after one BACK',
    () async {
      final result = await _uiTap(
        ['param-nowhere'],
        ['main_screen', 'sheet_adjust'],
      );
      expect(result.exitCode, 2);
      expect(result.stderr, contains("no node labelled 'param-nowhere'"));
      expect(_log(), [_tapAt('main_screen', 'openAdjust'), 'back']);
    },
  );

  test('a label absent after its sheet did not open sends no BACK', () async {
    final result = await _uiTap(['timer-nowhere'], ['main_screen']);
    expect(result.exitCode, 2);
    expect(result.stderr, contains("no node labelled 'timer-nowhere'"));
    expect(_log(), [_tapAt('main_screen', 'openTimer')]);
  });
}
