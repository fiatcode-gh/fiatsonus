// Applies the battery measurement's decision rule to run directories.
//
// Usage: dart tool/device/battery_decide.dart <stage1-run-dir>...
//        [--stage2 <stage2-run-dir>...]
//
// Each run directory is one battery_run.sh run: run.txt (variant=, minutes=)
// and a report.txt that ends in PASS and states
// battery_counter_mah_per_h. A run's session is its directory's parent.
// Prints RESULT lines and the verdict; exits 0 on any verdict, 1 for an
// invalid run set and 64 on a usage error.
import 'dart:io';

import 'src/battery_decide.dart';

const _usage =
    'usage: dart tool/device/battery_decide.dart <stage1-run-dir>... '
    '[--stage2 <stage2-run-dir>...]';

void main(List<String> args) {
  final dirs = <(String, int)>[];
  var stage = 1;
  for (final arg in args) {
    if (arg == '--stage2') {
      if (stage == 2) _usageError('--stage2 given twice');
      stage = 2;
    } else if (arg.startsWith('--')) {
      _usageError('unknown argument $arg');
    } else {
      if (!Directory(arg).existsSync()) _usageError('no directory $arg');
      dirs.add((arg, stage));
    }
  }
  if (!dirs.any((d) => d.$2 == 1)) _usageError('no stage-1 run directories');
  if (stage == 2 && !dirs.any((d) => d.$2 == 2)) {
    _usageError('--stage2 needs run directories after it');
  }

  try {
    stdout.writeln(
      decide([for (final (dir, stage) in dirs) _read(dir, stage)]).format(),
    );
  } on FormatException catch (e) {
    stderr.writeln('battery_decide.dart: ${e.message}');
    exitCode = 1;
  }
}

/// Reads one run directory; throws [FormatException] when it is not a valid
/// run.
BatteryRun _read(String path, int stage) {
  final dir = Directory(Directory(path).resolveSymbolicLinksSync());
  final name = dir.uri.pathSegments.lastWhere((s) => s.isNotEmpty);

  final run = <String, String>{};
  for (final line in _lines(dir, 'run.txt')) {
    final eq = line.indexOf('=');
    if (eq > 0) run[line.substring(0, eq)] = line.substring(eq + 1);
  }
  final variant = run['variant'];
  if (variant == null) throw FormatException('$path: no variant= in run.txt');
  final minutes = int.tryParse(run['minutes'] ?? '');
  if (minutes == null) throw FormatException('$path: no minutes= in run.txt');

  final report = _lines(dir, 'report.txt');
  if (report.isEmpty || report.last != 'PASS') {
    throw FormatException('$path: report did not pass');
  }
  const key = 'RESULT battery_counter_mah_per_h=';
  final value = report
      .where((l) => l.startsWith(key))
      .map((l) => double.tryParse(l.substring(key.length)))
      .firstOrNull;
  if (value == null) {
    throw FormatException('$path: no battery_counter_mah_per_h in report.txt');
  }

  return BatteryRun(
    name: name,
    stage: stage,
    session: dir.parent.path,
    variant: variant,
    minutes: minutes,
    mahPerHour: value,
  );
}

/// The non-empty lines of [file] in [dir], trailing whitespace removed.
List<String> _lines(Directory dir, String file) {
  final f = File('${dir.path}/$file');
  if (!f.existsSync()) throw FormatException('${dir.path}: no $file');
  return [
    for (final line in f.readAsLinesSync())
      if (line.trim().isNotEmpty) line.trimRight(),
  ];
}

Never _usageError(String message) {
  stderr
    ..writeln('battery_decide.dart: $message')
    ..writeln(_usage);
  exit(64);
}
