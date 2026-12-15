import 'dart:io';

import 'package:test/test.dart';

/// Runs `dart run tool/metrics.dart [args]` from the package directory.
Future<ProcessResult> _metrics(List<String> args) => Process.run(
  Platform.resolvedExecutable,
  ['run', 'tool/metrics.dart', ...args],
);

void main() {
  const slow = Timeout(Duration(minutes: 2));

  test('prints one FMETRIC line per render', () async {
    final r = await _metrics(['--secs', '12', '--from', '2']);
    expect(r.exitCode, 0, reason: '${r.stderr}');
    final lines = (r.stdout as String).trim().split('\n');
    expect(lines, hasLength(1));
    expect(
      lines.single,
      matches(
        RegExp(
          r'^FMETRIC v=1 scape=waterfall seed=1 rate=48000 '
          r'lufs=-?\d+\.\d\d phone_lufs=-?\d+\.\d\d below500=\d\.\d{3} '
          r'above2k=\d\.\d{3} gap=\d\.\d{3} crack_s=\d+\.\d\d '
          r'pop_s=\d+\.\d\d crest99=-?\d+\.\d$',
        ),
      ),
    );

    final o = await _metrics([
      ...['--scape', 'ocean', '--seed', '3', '--rate', '44100'],
      ...['--secs', '12', '--from', '2'],
    ]);
    expect(o.exitCode, 0, reason: '${o.stderr}');
    expect(
      (o.stdout as String).trim(),
      startsWith('FMETRIC v=1 scape=ocean seed=3 rate=44100 '),
    );
  }, timeout: slow);

  test('usage errors exit 64 and print nothing to stdout', () async {
    for (final args in [
      ['--scape', 'nope'],
      ['--param', 'nope=1'],
      ['--param', 'height'],
      ['--secs', 'abc'],
      ['--from', '-1'],
      ['--from', '7'],
      ['--bogus'],
    ]) {
      final r = await _metrics(['--secs', '12', ...args]);
      expect(r.exitCode, 64, reason: '$args');
      expect((r.stderr as String).trim(), isNotEmpty, reason: '$args');
      expect(r.stdout, isEmpty, reason: '$args');
    }
  }, timeout: slow);

  test('--help exits 0 and lists every option', () async {
    final r = await _metrics(['--help']);
    expect(r.exitCode, 0);
    for (final option in [
      '--scape',
      '--seed',
      '--rate',
      '--secs',
      '--from',
      '--param',
      '--help',
    ]) {
      expect(r.stdout, contains(option));
    }
  }, timeout: slow);
}
