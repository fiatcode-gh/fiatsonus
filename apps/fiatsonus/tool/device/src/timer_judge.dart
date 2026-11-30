import 'fstat.dart';

/// The judge's `RESULT` line and its `PASS` or `FAIL <reason>; …` line.
final class TimerVerdict {
  const TimerVerdict(this.lines);

  final List<String> lines;

  bool get passed => lines.last == 'PASS';

  String format() => lines.join('\n');
}

/// One flutter line of `logcat -v epoch -s flutter:I`.
typedef _Event = ({int ms, String payload, String line});

final _logLine = RegExp(
  r'^\s*(\d+)\.(\d{3})\s+\S+\s+\S+\s+[VDIWEF]\s+flutter\s*: ?(.*)$',
);
final _arm = RegExp(r'^FTIMER arm s=(\d+) until=(.*)$');

const _end = 'FTIMER end';
const _stopping = 'FSTATE phase=stopping';
const _idle = 'FSTATE phase=idle';
const _playing = 'FSTATE phase=playing';

/// Judges the last sleep-timer run in [flutterLog]: a countdown of [seconds]
/// armed right after playback started, ended by `FTIMER end`, then the 60 s
/// timer fade to idle with no interruption, cancel or other phase between,
/// and a clean last FSTAT line.
TimerVerdict judgeTimerRun(String flutterLog, {required int seconds}) {
  final events = <_Event>[
    for (final line in flutterLog.split('\n'))
      if (_logLine.firstMatch(line.trimRight()) case final m?)
        (
          ms: int.parse(m.group(1)!) * 1000 + int.parse(m.group(2)!),
          payload: m.group(3)!,
          line: line.trimRight(),
        ),
  ];
  final reasons = <String>[];

  final armAt = events.lastIndexWhere((e) => _arm.hasMatch(e.payload));
  int? timerS, e, st, i;
  String? until;
  Fstat? fstat;
  if (armAt < 0) {
    reasons.add('no FTIMER arm line');
  } else {
    final arm = events[armAt];
    final m = _arm.firstMatch(arm.payload)!;
    timerS = int.parse(m.group(1)!);
    until = m.group(2);
    if (timerS != seconds) reasons.add('timer_s=$timerS, expected $seconds');

    final playingAt = events.lastIndexWhere(
      (e) => e.payload == _playing,
      armAt,
    );
    if (playingAt < 0 || arm.ms - events[playingAt].ms > 2000) {
      reasons.add('no $_playing within 2 s before the arm');
    }

    final unexpected = <String>[];
    for (final event in events.skip(armAt + 1)) {
      final payload = event.payload;
      if (!payload.startsWith('FSTATE ') && !payload.startsWith('FTIMER ')) {
        continue;
      }
      if (payload == _idle) {
        i = event.ms;
        break;
      }
      if (e == null && st == null && payload == _end) {
        e = event.ms;
      } else if (e != null && st == null && payload == _stopping) {
        st = event.ms;
      } else {
        unexpected.add(payload);
      }
    }
    if (e == null) reasons.add('no $_end after the arm');
    if (st == null) reasons.add('no $_stopping after $_end');
    if (i == null) reasons.add('no $_idle after the arm');
    for (final payload in unexpected) {
      reasons.add('unexpected "$payload" between the arm and idle');
    }

    if (e != null) {
      _within(
        reasons,
        'countdown_s',
        e - arm.ms,
        seconds * 1000 - 1000,
        seconds * 1000 + 5000,
      );
    }
    if (e != null && st != null) {
      _within(reasons, 'stop_lag_s', st - e, 0, 1000);
    }
    if (st != null && i != null) {
      _within(reasons, 'fade_s', i - st, 60000, 66000);
    }
  }

  if (i != null) {
    final limit = i + 2000;
    for (final event in events) {
      if (event.ms > limit || !event.payload.startsWith('FSTAT ')) continue;
      try {
        fstat = parseFstat(event.line);
      } on FormatException catch (error) {
        reasons.add('bad FSTAT line: ${error.message}');
      }
    }
    if (fstat == null) {
      reasons.add('no FSTAT line at or before idle + 2 s');
    } else {
      for (final (name, value) in [
        ('underruns', fstat.underruns),
        ('overlaps', fstat.overlaps),
        ('faults', fstat.faults),
      ]) {
        if (value != 0) {
          reasons.add('$name=$value on the last FSTAT, expected 0');
        }
      }
    }
  }

  String secondsOf(int? from, int? to) => from == null || to == null
      ? 'none'
      : ((to - from) / 1000).toStringAsFixed(3);
  final armMs = armAt < 0 ? null : events[armAt].ms;
  return TimerVerdict([
    'RESULT timer_s=${timerS ?? 'none'} until=${until ?? 'none'} '
        'countdown_s=${secondsOf(armMs, e)} stop_lag_s=${secondsOf(e, st)} '
        'fade_s=${secondsOf(st, i)} underruns=${fstat?.underruns ?? 'none'} '
        'overlaps=${fstat?.overlaps ?? 'none'} faults=${fstat?.faults ?? 'none'} '
        'sessions=${fstat?.sessions ?? 'none'}',
    if (reasons.isEmpty) 'PASS' else 'FAIL ${reasons.join('; ')}',
  ]);
}

void _within(List<String> reasons, String name, int ms, int min, int max) {
  if (ms < min || ms > max) {
    String s(int v) => (v / 1000).toStringAsFixed(3);
    reasons.add('$name=${s(ms)} outside [${s(min)}, ${s(max)}]');
  }
}
