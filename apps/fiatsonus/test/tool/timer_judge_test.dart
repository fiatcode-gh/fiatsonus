import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/device/src/timer_judge.dart';

const _start = 1795226000000;

/// One `logcat -v epoch -s flutter:I` line [ms] after [_start].
String logLine(int ms, String payload) {
  final epochMs = _start + ms;
  final seconds = epochMs ~/ 1000;
  final millis = (epochMs % 1000).toString().padLeft(3, '0');
  return '         $seconds.$millis 24608 24650 I flutter : $payload';
}

String fstat(int ms, {int underruns = 0, int overlaps = 0, int faults = 0}) =>
    logLine(
      ms,
      'FSTAT v=1 sink=soloud rate=48000 play_us=1000000 render_us=15000 '
      'max_render_us=900 frames=48000 underruns=$underruns starved_us=0 '
      'overlaps=$overlaps faults=$faults sessions=1',
    );

/// A 900 s timer run: playing, arm, end, stopping and idle, with FSTAT lines
/// every 10 minutes and one after idle. [countdownMs] and [fadeMs] move the
/// end and the idle line; [between] is inserted 100 s after the arm.
String run({
  int seconds = 900,
  int countdownMs = 900400,
  int fadeMs = 60512,
  bool end = true,
  List<String Function(int ms)> between = const [],
  int lastUnderruns = 0,
}) {
  const arm = 300;
  final e = arm + countdownMs;
  final st = e + 50;
  final i = st + fadeMs;
  return [
    '--------- beginning of main',
    logLine(0, 'FSTATE phase=starting'),
    logLine(100, 'FSTATE phase=playing'),
    logLine(arm, 'FTIMER arm s=$seconds until=23:40'),
    for (final line in between) line(arm + 100000),
    fstat(600000),
    if (end) logLine(e, 'FTIMER end'),
    logLine(st, 'FSTATE phase=stopping'),
    logLine(i, 'FSTATE phase=idle'),
    fstat(i + 1000, underruns: lastUnderruns),
    fstat(i + 2500, underruns: 7),
    '',
  ].join('\n');
}

void main() {
  test('a clean run passes', () {
    final verdict = judgeTimerRun(run(), seconds: 900);

    expect(verdict.lines, [
      'RESULT timer_s=900 until=23:40 countdown_s=900.400 stop_lag_s=0.050 '
          'fade_s=60.512 underruns=0 overlaps=0 faults=0 sessions=1',
      'PASS',
    ]);
    expect(verdict.passed, isTrue);
  });

  test('a 3.5 s fade fails on fade_s', () {
    final verdict = judgeTimerRun(run(fadeMs: 3500), seconds: 900);

    expect(verdict.passed, isFalse);
    expect(verdict.lines.last, startsWith('FAIL '));
    expect(verdict.lines.last, contains('fade_s'));
  });

  test('an 880 s countdown fails', () {
    final verdict = judgeTimerRun(run(countdownMs: 880000), seconds: 900);

    expect(verdict.passed, isFalse);
    expect(verdict.lines.last, contains('countdown_s'));
  });

  test('an arm for 1800 s when 900 is expected fails', () {
    final verdict = judgeTimerRun(run(seconds: 1800), seconds: 900);

    expect(verdict.passed, isFalse);
    expect(verdict.lines.last, contains('timer_s'));
  });

  test('a run without FTIMER end fails', () {
    final verdict = judgeTimerRun(run(end: false), seconds: 900);

    expect(verdict.passed, isFalse);
    expect(verdict.lines.first, contains('countdown_s=none'));
    expect(verdict.lines.last, contains('FTIMER end'));
  });

  test('an interruption between the arm and idle fails', () {
    final verdict = judgeTimerRun(
      run(between: [(ms) => logLine(ms, 'FSTATE phase=interrupted')]),
      seconds: 900,
    );

    expect(verdict.passed, isFalse);
    expect(verdict.lines.last, contains('phase=interrupted'));
  });

  test('a cancel between the arm and idle fails', () {
    final verdict = judgeTimerRun(
      run(between: [(ms) => logLine(ms, 'FTIMER cancel')]),
      seconds: 900,
    );

    expect(verdict.passed, isFalse);
    expect(verdict.lines.last, contains('FTIMER cancel'));
  });

  test('an underrun on the last FSTAT fails', () {
    final verdict = judgeTimerRun(run(lastUnderruns: 1), seconds: 900);

    expect(verdict.passed, isFalse);
    expect(verdict.lines.first, contains('underruns=1'));
    expect(verdict.lines.last, contains('underruns'));
  });

  test('an earlier aborted arm is ignored', () {
    final aborted = [
      logLine(-60000, 'FSTATE phase=playing'),
      logLine(-59900, 'FTIMER arm s=1800 until=00:10'),
      logLine(-30000, 'FTIMER cancel'),
      logLine(-29950, 'FSTATE phase=stopping'),
      logLine(-26000, 'FSTATE phase=idle'),
    ].join('\n');

    final verdict = judgeTimerRun('$aborted\n${run()}', seconds: 900);

    expect(verdict.lines.last, 'PASS');
  });

  test('a run whose playing line is more than 2 s before the arm fails', () {
    final log = run().replaceFirst(
      logLine(100, 'FSTATE phase=playing'),
      logLine(-2000, 'FSTATE phase=playing'),
    );

    final verdict = judgeTimerRun(log, seconds: 900);

    expect(verdict.passed, isFalse);
    expect(verdict.lines.last, contains('phase=playing'));
  });

  test('a log without an arm fails with every value none', () {
    final verdict = judgeTimerRun(
      logLine(0, 'FSTATE phase=idle'),
      seconds: 900,
    );

    expect(
      verdict.lines.first,
      'RESULT timer_s=none until=none countdown_s=none stop_lag_s=none '
      'fade_s=none underruns=none overlaps=none faults=none sessions=none',
    );
    expect(verdict.lines.last, startsWith('FAIL '));
  });

  group('CLI', () {
    late Directory tmp;
    setUp(() => tmp = Directory.systemTemp.createTempSync('timer_judge_test'));
    tearDown(() => tmp.deleteSync(recursive: true));

    Future<ProcessResult> judge(List<String> args) =>
        Process.run('dart', ['tool/device/timer_judge.dart', ...args]);

    String write(String text) {
      final file = File('${tmp.path}/flutter.txt')..writeAsStringSync(text);
      return file.path;
    }

    test('usage errors exit 64', () async {
      final log = write(run());
      for (final args in [
        <String>[],
        [log],
        ['--seconds', 'x', log],
        ['--seconds', '900'],
        ['--seconds', '900', '${tmp.path}/nope'],
      ]) {
        final result = await judge(args);
        expect(result.exitCode, 64, reason: '$args ${result.stderr}');
      }
    });

    test('a passing log exits 0', () async {
      final result = await judge(['--seconds', '900', write(run())]);

      expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
      expect((result.stdout as String).trim().split('\n').last, 'PASS');
    });

    test('a failing log exits 1', () async {
      final result = await judge([
        '--seconds',
        '900',
        write(run(fadeMs: 3500)),
      ]);

      expect(result.exitCode, 1, reason: '${result.stdout}${result.stderr}');
      expect(result.stdout, contains('FAIL '));
    });
  });
}
