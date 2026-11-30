// Judges a sleep-timer run from the app's flutter log.
//
// Usage: dart tool/device/timer_judge.dart --seconds <n> <flutter-log-file>
//
// The file is `logcat -v epoch -s flutter:I` output (timer_run.sh's
// flutter.txt). Prints a RESULT line and PASS or FAIL with the reasons;
// exits 0 on PASS, 1 on FAIL and 64 on a usage error.
import 'dart:io';

import 'src/timer_judge.dart';

const _usage =
    'usage: dart tool/device/timer_judge.dart --seconds <n> <flutter-log-file>';

void main(List<String> args) {
  int? seconds;
  String? path;
  for (var k = 0; k < args.length; k++) {
    final arg = args[k];
    if (arg == '--seconds') {
      if (seconds != null) _usageError('--seconds given twice');
      if (k + 1 >= args.length) _usageError('--seconds needs a value');
      seconds = int.tryParse(args[++k]);
      if (seconds == null || seconds <= 0) {
        _usageError('--seconds must be a positive integer');
      }
    } else if (arg.startsWith('--')) {
      _usageError('unknown argument $arg');
    } else {
      if (path != null) _usageError('more than one log file');
      path = arg;
    }
  }
  if (seconds == null) _usageError('no --seconds');
  if (path == null) _usageError('no log file');
  final file = File(path);
  if (!file.existsSync()) _usageError('no file $path');

  final verdict = judgeTimerRun(file.readAsStringSync(), seconds: seconds);
  stdout.writeln(verdict.format());
  if (!verdict.passed) exitCode = 1;
}

Never _usageError(String message) {
  stderr
    ..writeln('timer_judge.dart: $message')
    ..writeln(_usage);
  exit(64);
}
