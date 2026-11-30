import 'package:flutter_test/flutter_test.dart';

import '../../tool/device/src/battery_state.dart';
import 'fixtures.dart';

void main() {
  test('the fixture parses to counter, level, powered, voltage, temp', () {
    final state = parseBatteryState(fixture('battery.txt'));

    expect(state.chargeCounterUah, 5010642);
    expect(state.level, 90);
    expect(state.powered, isTrue);
    expect(state.voltageMv, 4306);
    expect(state.tenthsC, 270);
  });

  test('every source powered: false is not powered', () {
    final text = fixture('battery.txt')
        .replaceFirst('AC powered: true', 'AC powered: false');

    expect(parseBatteryState(text).powered, isFalse);
  });

  test('no powered lines leave powered unknown', () {
    final text = fixture('battery.txt')
        .split('\n')
        .where((line) => !line.contains(' powered: '))
        .join('\n');

    expect(parseBatteryState(text).powered, isNull);
  });

  test('USB powered alone is powered', () {
    final text = fixture('battery.txt')
        .replaceFirst('AC powered: true', 'AC powered: false')
        .replaceFirst('USB powered: false', 'USB powered: true');

    expect(parseBatteryState(text).powered, isTrue);
  });

  test('no voltage or temperature leaves them null', () {
    final text = fixture('battery.txt')
        .split('\n')
        .where((line) => !RegExp(r'^\s*(voltage|temperature):').hasMatch(line))
        .join('\n');

    final state = parseBatteryState(text);
    expect(state.voltageMv, isNull);
    expect(state.tenthsC, isNull);
  });

  test('a missing Charge counter is a FormatException', () {
    final text = fixture('battery.txt')
        .replaceFirst('Charge counter: 5010642', '');

    expect(() => parseBatteryState(text), throwsFormatException);
  });
}
