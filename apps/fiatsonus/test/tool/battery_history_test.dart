import 'package:flutter_test/flutter_test.dart';

import '../../tool/device/src/battery_history.dart';
import 'snapshot_pair.dart';

void main() {
  group('findRunWindow', () {
    final t0 = DateTime.utc(2026, 11, 21, 12);
    final t1 = DateTime.utc(2026, 11, 21, 12, 10);

    RunWindow windowOf(List<String> entries) =>
        findRunWindow(historyOf(entries), t0: t0, t1: t1);

    test('carries state from before t0 and reports the in-run charge', () {
      final window = windowOf(kRunHistory);

      expect(window.chargeAtT0Mah, 4000);
      expect(window.chargeAtT0Stamp, DateTime.utc(2026, 11, 21, 11, 59, 50));
      expect(window.chargeAtT1Mah, 3980);
      expect(window.chargeAtT1Stamp, DateTime.utc(2026, 11, 21, 12, 9, 40));
      expect(window.plugAtT0, 'none');
      expect(window.plugInRun, isEmpty);
      expect(window.screenOnAtT0, isFalse);
      expect(window.screenOnEvents, 0);
      expect(window.screenDozeEvents, 0);
      expect(window.stale, isFalse);
    });

    test('+screen in the run counts; -screen and +screen after t1 do not', () {
      final window = windowOf([
        '11-21 11:59:50.000 090 plug=none charge=4000 -screen',
        '11-21 12:02:00.000 090 +screen',
        '11-21 12:03:00.000 090 -screen',
        '11-21 12:10:30.000 090 +screen',
      ]);

      expect(window.screenOnEvents, 1);
      expect(window.screenOnAtT0, isFalse);
    });

    test('no screen token before t0 leaves the screen state unknown', () {
      final window = windowOf([
        '11-21 11:59:50.000 090 plug=none charge=4000',
        '11-21 12:09:40.000 090 charge=3980',
      ]);

      expect(window.screenOnAtT0, isNull);
    });

    test('the last screen token at or before t0 decides', () {
      final window = windowOf([
        '11-21 11:59:50.000 090 plug=none charge=4000 -screen',
        '11-21 12:00:00.000 090 +screen',
      ]);

      expect(window.screenOnAtT0, isTrue);
      expect(window.screenOnEvents, 0);
    });

    test('plug values before t0 and inside the run', () {
      final inRun = windowOf([
        '11-21 11:59:50.000 090 plug=none charge=4000 -screen',
        '11-21 12:05:00.000 090 plug=usb',
        '11-21 12:06:00.000 090 plug=none',
      ]);
      final before = windowOf([
        '11-21 11:59:50.000 090 plug=ac charge=4000 -screen',
        '11-21 12:09:40.000 090 charge=3980',
      ]);

      expect(inRun.plugAtT0, 'none');
      expect(inRun.plugInRun, ['usb']);
      expect(before.plugAtT0, 'ac');
      expect(before.plugInRun, isEmpty);
    });

    test('+screen_doze counts only as doze', () {
      final window = windowOf([
        '11-21 11:59:50.000 090 plug=none charge=4000 -screen',
        '11-21 12:04:00.000 090 +screen_doze',
        '11-21 12:05:00.000 090 -screen_doze',
        '11-21 12:06:00.000 090 +screen_doze',
      ]);

      expect(window.screenDozeEvents, 2);
      expect(window.screenOnEvents, 0);
      expect(window.screenOnAtT0, isFalse);
    });

    test('a last line more than 600 s before t1 is stale', () {
      final stale = windowOf([
        '11-21 11:59:59.000 090 plug=none charge=4000 -screen',
      ]);
      final live = windowOf([
        '11-21 12:00:00.000 090 plug=none charge=4000 -screen',
      ]);

      expect(stale.stale, isTrue);
      expect(live.stale, isFalse);
    });

    test('a history without stamped lines is stale', () {
      expect(windowOf([]).stale, isTrue);
    });

    test('a charge stated only before t0 carries to t1', () {
      final window = windowOf([
        '11-21 11:59:50.000 090 plug=none charge=4000 -screen',
        '11-21 12:09:40.000 090 volt=4000',
      ]);

      expect(window.chargeAtT1Mah, 4000);
      expect(window.chargeAtT1Stamp, DateTime.utc(2026, 11, 21, 11, 59, 50));
    });
  });
}
