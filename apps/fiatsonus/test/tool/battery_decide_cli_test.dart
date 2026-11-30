import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Runs the CLI the way the session steps do: `dart
/// tool/device/battery_decide.dart` from the package root.
Future<ProcessResult> runDecide(List<String> args) =>
    Process.run('dart', ['tool/device/battery_decide.dart', ...args]);

void main() {
  late Directory tmp;
  var serial = 0;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('battery_decide_cli_test');
    serial = 0;
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  /// Writes a run directory per I3 under `<tmp>/<session>/` and returns it.
  String writeRun(
    String session,
    String variant,
    double? mahPerHour, {
    String last = 'PASS',
  }) {
    final dir = Directory('${tmp.path}/$session/run${++serial}-$variant')
      ..createSync(recursive: true);
    File('${dir.path}/run.txt').writeAsStringSync(
      'variant=$variant\nminutes=30\napk=/x/$variant.apk\n'
      'apk_sha256=ab\ndevice_apk_sha256=ab\nexit=0\n',
    );
    File('${dir.path}/report.txt').writeAsStringSync(
      [
        'RESULT wall_s=1800.000',
        if (mahPerHour != null)
          'RESULT battery_counter_mah_per_h=${mahPerHour.toStringAsFixed(2)}',
        'CPU PASS render_ratio_pct=1.00 limit_pct=5.00',
        last,
        '',
      ].join('\n'),
    );
    return dir.path;
  }

  List<String> stage1Of(List<double> a, List<double> s) => [
    for (final v in a) writeRun('stage1', 'A', v),
    for (final v in s) writeRun('stage1', 'S', v),
  ];

  List<String> linesOf(ProcessResult result) =>
      (result.stdout as String).trim().split('\n');

  test('usage errors exit 64', () async {
    final runs = stage1Of([100, 100], [60, 60]);

    final noArgs = await runDecide([]);
    final emptyStage2 = await runDecide([...runs, '--stage2']);
    final twice = await runDecide([
      ...runs,
      '--stage2',
      runs.first,
      '--stage2',
      runs.last,
    ]);
    final missing = await runDecide([...runs, '${tmp.path}/nope']);

    for (final result in [noArgs, emptyStage2, twice, missing]) {
      expect(result.exitCode, 64, reason: '${result.stderr}');
    }
  });

  test('a run whose report failed exits 1', () async {
    final runs = [
      ...stage1Of([80.0, 80.5], [78.0]),
      writeRun('stage1', 'S', 78.5, last: 'FAIL underruns 1 != 0'),
    ];

    final result = await runDecide(runs);

    expect(result.exitCode, 1, reason: '${result.stdout}${result.stderr}');
    expect(result.stderr, contains('report did not pass'));
  });

  test('a run without the drain result exits 1', () async {
    final runs = [
      ...stage1Of([80.0, 80.5], [78.0]),
      writeRun('stage1', 'S', null),
    ];

    final result = await runDecide(runs);

    expect(result.exitCode, 1, reason: '${result.stdout}${result.stderr}');
    expect(result.stderr, contains('battery_counter_mah_per_h'));
  });

  test('four stage-1 runs decide no engine work', () async {
    final result = await runDecide(stage1Of([80.0, 80.5], [78.0, 78.5]));

    expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
    expect(linesOf(result), contains('RESULT E_pct=2.49'));
    expect(linesOf(result).last, 'DECISION no-engine-work');
  });

  test('both stages decide burst rendering with the note', () async {
    final stage1 = stage1Of([100, 100], [60, 60]);
    final stage2 = [
      writeRun('stage2', 'A', 100),
      writeRun('stage2', 'B', 75),
      writeRun('stage2', 'A', 100),
      writeRun('stage2', 'B', 75),
    ];

    final result = await runDecide([...stage1, '--stage2', ...stage2]);

    expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
    final lines = linesOf(result);
    expect(lines.sublist(lines.length - 2), [
      'DECISION burst-rendering',
      'NOTE native-core-after-burst',
    ]);
  });

  test('stage 2 in the stage-1 session exits 1', () async {
    final stage1 = stage1Of([100, 100], [60, 60]);
    final stage2 = [
      writeRun('stage1', 'A', 100),
      writeRun('stage1', 'B', 75),
      writeRun('stage1', 'A', 100),
      writeRun('stage1', 'B', 75),
    ];

    final result = await runDecide([...stage1, '--stage2', ...stage2]);

    expect(result.exitCode, 1, reason: '${result.stdout}${result.stderr}');
    expect(result.stderr, startsWith('battery_decide.dart: '));
  });
}
