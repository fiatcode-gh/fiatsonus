/// What `dumpsys battery` says. [powered] is null when no `<source> powered:`
/// line exists; [voltageMv] and [tenthsC] (tenths of a degree Celsius) are
/// null when their line is absent.
typedef BatteryState = ({
  int chargeCounterUah,
  int level,
  bool? powered,
  int? voltageMv,
  int? tenthsC,
});

final _chargeCounter = RegExp(
  r'^\s*Charge counter: (\d+)\s*$',
  multiLine: true,
);
final _batteryLevel = RegExp(r'^\s*level: (\d+)\s*$', multiLine: true);
final _powered = RegExp(
  r'^\s*(AC|USB|Wireless|Dock) powered: (true|false)\s*$',
  multiLine: true,
);
final _voltage = RegExp(r'^\s*voltage: (\d+)\s*$', multiLine: true);
final _temperature = RegExp(r'^\s*temperature: (-?\d+)\s*$', multiLine: true);

/// `Charge counter` (µAh), `level` (%), whether any source powers the phone,
/// `voltage` (mV) and `temperature` of `dumpsys battery`.
BatteryState parseBatteryState(String text) {
  final counter = _chargeCounter.firstMatch(text);
  final level = _batteryLevel.firstMatch(text);
  if (counter == null) throw FormatException('no Charge counter', text);
  if (level == null) throw FormatException('no level', text);
  final sources = [
    for (final match in _powered.allMatches(text)) match.group(2) == 'true',
  ];
  int? intOf(RegExp pattern) {
    final match = pattern.firstMatch(text);
    return match == null ? null : int.parse(match.group(1)!);
  }

  return (
    chargeCounterUah: int.parse(counter.group(1)!),
    level: int.parse(level.group(1)!),
    powered: sources.isEmpty ? null : sources.contains(true),
    voltageMv: intOf(_voltage),
    tenthsC: intOf(_temperature),
  );
}
