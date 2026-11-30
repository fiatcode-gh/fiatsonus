import '../../tool/device/src/report.dart';
import 'fixtures.dart';

const kEpoch0 = 1795226960000;
const kWallSeconds = 600;
const kEpoch1 = kEpoch0 + kWallSeconds * 1000;

/// The phone's local clock at t0 and t1. The report never compares `local`
/// with `epoch_ms`, so these are chosen to span the real unplugged window of
/// `batterystats_history_anchored.txt` (11-21 12:17:54.666 to 11-22
/// 09:55:24.736) rather than the 600 s of `epoch_ms`.
const kLocal0 = '2026-11-21 12:00:00';
const kLocal1 = '2026-11-22 10:03:00';

/// `time.txt` as `snapshot.sh` writes it.
String timeTxt({
  required int epochMs,
  required String uptimeS,
  String? local,
}) =>
    'epoch_ms=$epochMs\nuptime_s=$uptimeS\n'
    '${local == null ? '' : 'local=$local\n'}';

/// `battery.txt` of the fixture with its `Charge counter` and `level` set,
/// and `AC powered` set to [powered] when given.
String batteryTxt({
  required int chargeCounter,
  required int level,
  bool? powered,
}) {
  final text = fixture('battery.txt')
      .replaceFirst('Charge counter: 5010642', 'Charge counter: $chargeCounter')
      .replaceFirst('  level: 90', '  level: $level');
  return powered == null
      ? text
      : text.replaceFirst('AC powered: true', 'AC powered: $powered');
}

/// [batteryTxt] without any `<source> powered:` line.
String batteryTxtWithoutPowered({
  required int chargeCounter,
  required int level,
}) => batteryTxt(
  chargeCounter: chargeCounter,
  level: level,
).split('\n').where((line) => !line.contains(' powered: ')).join('\n');

/// `wakefulness.txt` as the battery-run script writes it.
String wakefulnessTxt(String value) => '  mWakefulness=$value\n';

/// The t0 snapshot of a passing pair: playing for 20 s, AudioFlinger already
/// counting 2 underruns on the app's track (only differences matter).
Map<String, String> passingT0() => {
  'time.txt': timeTxt(epochMs: kEpoch0, uptimeS: '1000.00', local: kLocal0),
  'pid.txt': '$kPlayerPid\n',
  'proc_stat.txt': procStat(utime: 1000, stime: 500),
  'task_stat.txt': taskStats(),
  'audio_flinger.txt': activeAudioFlinger(underruns: 2),
  'fstat.txt': fstatLine(
    epochMs: kEpoch0 - 5000,
    playUs: 20000000,
    renderUs: 200000,
    frames: 960000,
  ),
  'services.txt': audioServiceServices(),
  'battery.txt': fixture('battery.txt'),
};

/// The t1 snapshot of a passing pair, 600 s later: 1 % render time, 2 % of a
/// core, every counter unchanged, no frame deficit, the 21.6 h unplugged
/// window of the real history after t0, and a charge counter 338.6 mAh and
/// 3 % lower than t0's.
Map<String, String> passingT1() => {
  'time.txt': timeTxt(epochMs: kEpoch1, uptimeS: '1600.00', local: kLocal1),
  'pid.txt': '$kPlayerPid\n',
  'proc_stat.txt': procStat(utime: 2000, stime: 700),
  'task_stat.txt': taskStats(extraTicks: {10630: 900, 10696: 300}),
  'audio_flinger.txt': activeAudioFlinger(underruns: 2),
  'fstat.txt': t1Fstat(),
  'services.txt': audioServiceServices(),
  'battery.txt': batteryTxt(chargeCounter: 4672042, level: 87),
  'batterystats_history.txt': fixture('batterystats_history_anchored.txt'),
};

/// [passingT1] with a render ratio of [pct] % and enough process CPU that
/// the CPU cross-check still holds.
Map<String, String> t1AtRenderPct(int pct, {int underruns = 0}) => passingT1()
  ..['fstat.txt'] = t1Fstat(
    renderUs: 200000 + kWallSeconds * pct * 10000,
    underruns: underruns,
  )
  ..['proc_stat.txt'] = procStat(utime: 1000 + kWallSeconds * pct, stime: 700);

/// A `dumpsys batterystats --history` made of [entries], each a history line
/// without its two leading spaces.
String historyOf(List<String> entries) => [
  'Battery History [Format: 2] (1% used, 41KB used of 4096KB, 17 strings '
      'using 1KB):',
  for (final entry in entries) '  $entry',
  '',
].join('\n');

/// The passing t1 `FSTAT` line, with any field overridden.
String t1Fstat({
  int epochMs = kEpoch1 - 5000,
  int rate = 48000,
  int playUs = 20000000 + kWallSeconds * 1000000,
  int renderUs = 200000 + kWallSeconds * 10000,
  int frames = 960000 + kWallSeconds * 48000,
  int underruns = 0,
  int starvedUs = 0,
  int overlaps = 0,
  int faults = 0,
}) => fstatLine(
  epochMs: epochMs,
  rate: rate,
  playUs: playUs,
  renderUs: renderUs,
  frames: frames,
  underruns: underruns,
  starvedUs: starvedUs,
  overlaps: overlaps,
  faults: faults,
);

Report reportOf(
  Map<String, String> t0,
  Map<String, String> t1, {
  bool battery = false,
  bool batteryRun = false,
  bool expectForeground = false,
  int minBatteryWindowSeconds = 3600,
}) => buildReport(
  Snapshot('t0', t0),
  Snapshot('t1', t1),
  ReportOptions(
    battery: battery,
    batteryRun: batteryRun,
    expectForeground: expectForeground,
    minBatteryWindowSeconds: minBatteryWindowSeconds,
  ),
);

/// The phone's local clock at t0 and t1 of a battery-run pair: 600 s apart,
/// like `epoch_ms`.
const kRunLocal0 = '2026-11-21 12:00:00';
const kRunLocal1 = '2026-11-21 12:10:00';

/// The battery history of a passing battery-run pair: unplugged with the
/// screen off before t0, a charge 10 s before t0 and 20 s before t1, and a
/// `+screen` after t1.
const kRunHistory = [
  '11-21 11:59:50.000 090 status=discharging plug=none charge=4000 -screen',
  '11-21 12:09:40.000 090 charge=3980',
  '11-21 12:10:30.000 090 +screen',
];

/// The t0 snapshot of a passing battery-run pair: unplugged, asleep.
Map<String, String> batteryRunT0() => passingT0()
  ..['time.txt'] = timeTxt(
    epochMs: kEpoch0,
    uptimeS: '1000.00',
    local: kRunLocal0,
  )
  ..['battery.txt'] = batteryTxt(
    chargeCounter: 4000500,
    level: 90,
    powered: false,
  )
  ..['wakefulness.txt'] = wakefulnessTxt('Asleep');

/// The t1 snapshot of a passing battery-run pair: 20.0 mAh off the charge
/// counter in 600 s, still unplugged and asleep, with [history] as the
/// battery history.
Map<String, String> batteryRunT1({List<String> history = kRunHistory}) =>
    passingT1()
      ..['time.txt'] = timeTxt(
        epochMs: kEpoch1,
        uptimeS: '1600.00',
        local: kRunLocal1,
      )
      ..['battery.txt'] = batteryTxt(
        chargeCounter: 3980500,
        level: 90,
        powered: false,
      )
      ..['wakefulness.txt'] = wakefulnessTxt('Asleep')
      ..['batterystats_history.txt'] = historyOf(history);
