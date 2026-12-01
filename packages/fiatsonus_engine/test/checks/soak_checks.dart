// Long run (PLAN 4.6, N11): the AOT-compiled soak tool renders 8 simulated
// hours per rate with the VM's GC log on. Each soundscape's soak test calls
// [defineSoakChecks]; run them with `dart test -t soak`.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:test/test.dart';

import 'soundscape_checks.dart';

const _hours = 8;
const _windowsPerHour = 6;
final _gcLine = RegExp('Scavenge|MarkSweep|MarkCompact');

/// What one soundscape's soak run must hold.
final class SoakConfig {
  const SoakConfig({
    required this.scape,
    required this.lufsMin,
    required this.lufsMax,
    required this.meterSeconds,
    required this.windowsPerGroup,
  });

  /// Soundscape id passed to `--scape`.
  final String scape;

  /// Band of the first loudness group, LUFS.
  final double lufsMin;
  final double lufsMax;

  /// Seconds metered at the start of each 600 s window (`--meter-secs`).
  final int meterSeconds;

  /// Consecutive window values joined (by power mean) into one group.
  final int windowsPerGroup;
}

/// Power mean of [values] in LUFS: `10·log10(mean(10^(L/10)))`.
double _powerMean(Iterable<num> values) {
  var sum = 0.0;
  var n = 0;
  for (final l in values) {
    sum += math.pow(10, l / 10);
    n++;
  }
  return 10 * math.log(sum / n) / math.ln10;
}

/// Defines the soak test for [c] at every rate in [checkRates].
void defineSoakChecks(SoakConfig c) {
  late Directory tmp;
  late String exe;

  setUpAll(() async {
    tmp = Directory.systemTemp.createTempSync('${c.scape}_soak_test');
    exe = '${tmp.path}/soak';
    final r = await Process.run(Platform.resolvedExecutable, [
      'compile',
      'exe',
      'tool/soak.dart',
      '-o',
      exe,
    ]);
    expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
  });
  tearDownAll(() => tmp.deleteSync(recursive: true));

  for (final rate in checkRates) {
    test('${c.scape} $rate Hz: $_hours hours steady, no GC, stable RSS and '
        'loudness', () async {
      final r = await Process.run(
        exe,
        [
          '--scape',
          c.scape,
          '--hours',
          '$_hours',
          '--rate',
          '$rate',
          '--meter-secs',
          '${c.meterSeconds}',
        ],
        environment: {'DART_VM_OPTIONS': '--verbose_gc'},
      );
      final err = (r.stderr as String).split('\n');
      expect(r.exitCode, 0, reason: r.stderr as String);

      final begin = err.indexOf('SOAK-STEADY-BEGIN');
      final end = err.indexOf('SOAK-STEADY-END');
      final garbage = err.indexOf('SOAK-GARBAGE-DONE');
      expect(begin, greaterThanOrEqualTo(0), reason: 'begin marker');
      expect(end, greaterThan(begin), reason: 'end marker after begin');
      expect(garbage, greaterThan(end), reason: 'garbage marker after end');

      int gcLines(int from, int to) =>
          err.sublist(from + 1, to).where(_gcLine.hasMatch).length;
      final steadyGc = gcLines(begin, end);
      final garbageGc = gcLines(end, garbage);
      final summary = (r.stdout as String).trim().split('\n').single;
      final json = jsonDecode(summary) as Map<String, Object?>;
      final rss = (json['rssBytes']! as List<Object?>).cast<int>();
      final lufs = (json['lufs']! as List<Object?>).cast<num>();
      final groups = [
        for (
          var i = 0;
          i + c.windowsPerGroup <= lufs.length;
          i += c.windowsPerGroup
        )
          _powerMean(lufs.sublist(i, i + c.windowsPerGroup)),
      ];
      // The measured values belong in the run's log, pass or fail.
      print(
        '$summary\nGC lines: steady $steadyGc, garbage $garbageGc\n'
        'group LUFS (${c.windowsPerGroup} windows each): '
        '${groups.map((g) => g.toStringAsFixed(2)).join(' ')}',
      );
      expect(steadyGc, 0, reason: 'GC in the steady phase');
      expect(garbageGc, greaterThan(0), reason: 'GC log must be on');

      expect(rss, hasLength(_hours * _windowsPerHour));
      expect(lufs, hasLength(_hours * _windowsPerHour));
      final rssSpread =
          rss.reduce((a, b) => a > b ? a : b) -
          rss.reduce((a, b) => a < b ? a : b);
      expect(rssSpread, lessThanOrEqualTo(4 * 1024 * 1024), reason: 'RSS');
      expect(json['maxVoices'], lessThanOrEqualTo(64));
      expect(json['peak'], lessThanOrEqualTo(maxLegalPeak));
      expect(json['faultBlocks'], 0);
      expect(groups, hasLength(lufs.length ~/ c.windowsPerGroup));
      expect(groups.first, inInclusiveRange(c.lufsMin, c.lufsMax));
      for (var i = 0; i < groups.length; i++) {
        expect(groups[i], closeTo(groups.first, 0.5), reason: 'group $i');
      }
    });
  }
}
