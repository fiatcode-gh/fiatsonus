import 'dart:math' as math;

/// One valid run: its stage (1 or 2), session (its run dir's parent),
/// variant letter ('A', 'S' or 'B'), length and drain.
final class BatteryRun {
  const BatteryRun({
    required this.name,
    required this.stage,
    required this.session,
    required this.variant,
    required this.minutes,
    required this.mahPerHour,
  });

  final String name;
  final int stage;
  final String session;
  final String variant;
  final int minutes;
  final double mahPerHour;
}

/// The rule's figures and its verdict.
final class Decision {
  const Decision(this.results, this.verdict);

  /// `RESULT` key and value, in output order.
  final Map<String, String> results;

  /// One verdict line (`DECISION …`, `NEXT …` or `ESCALATE …`), followed by
  /// `NOTE native-core-after-burst` when it applies.
  final List<String> verdict;

  /// `RESULT k=v` lines, then the verdict lines.
  String format() => [
    for (final MapEntry(:key, :value) in results.entries) 'RESULT $key=$value',
    ...verdict,
  ].join('\n');
}

/// Applies the contract's decision rule to stage-1 runs (A and S) and, when
/// present, stage-2 runs (A and B).
///
/// Throws [FormatException] for an invalid run set.
Decision decide(List<BatteryRun> runs) {
  for (final run in runs) {
    if (run.stage != 1 && run.stage != 2) {
      throw FormatException('${run.name}: stage ${run.stage} is not 1 or 2');
    }
  }
  final stage1 = runs.where((r) => r.stage == 1).toList();
  final stage2 = runs.where((r) => r.stage == 2).toList();
  if (stage1.isEmpty) throw const FormatException('no stage-1 runs');

  final (a1, s) = _pair(stage1, 1, 'A', 'S');
  final session1 = _session(stage1, 1);
  final (a2, b) = stage2.isEmpty ? (null, null) : _pair(stage2, 2, 'A', 'B');
  if (stage2.isNotEmpty && _session(stage2, 2) == session1) {
    throw FormatException('stage 2 is in the stage-1 session $session1');
  }
  final minutes = runs.first.minutes;
  for (final run in runs) {
    if (run.minutes != minutes) {
      throw FormatException(
        '${run.name}: ${run.minutes} minutes, '
        '${runs.first.name}: $minutes minutes',
      );
    }
  }

  final results = <String, String>{
    'runs_stage1': 'A:${a1.length},S:${s.length}',
    if (a2 != null) 'runs_stage2': 'A:${a2.length},B:${b!.length}',
    'minutes': '$minutes',
  };

  final meanA1 = _mean(a1);
  final meanS = _mean(s);
  final rangeA1 = _range(a1);
  final rangeS = _range(s);
  final spread1 = math.max(rangeA1, rangeS);
  final d1 = meanA1 - meanS;
  final readable1 = d1.abs() > spread1;
  final e = d1 / meanA1;
  results.addAll({
    'mean_A1': _f(meanA1),
    'mean_S': _f(meanS),
    'range_A1': _f(rangeA1),
    'range_S': _f(rangeS),
    'spread_stage1': _f(spread1),
    'spread_stage1_pct_of_A1': _f(spread1 / meanA1 * 100),
    'diff_A1_S': _f(d1),
    'readable_A1_S': _yesNo(readable1),
    'E_pct': _f(e * 100),
  });

  final String verdict1;
  if (readable1) {
    verdict1 = e < 0.10 ? 'DECISION no-engine-work' : 'NEXT stage2';
  } else if (spread1 <= 0.10 * meanA1) {
    verdict1 = 'DECISION no-engine-work';
  } else if (minutes == 30 && a1.length == 2) {
    verdict1 = 'NEXT extra-pair';
  } else if (minutes == 30) {
    verdict1 = 'NEXT one-hour';
  } else {
    verdict1 = 'ESCALATE stage1-unreadable';
  }
  if (a2 == null) return Decision(results, [verdict1]);
  if (verdict1 != 'NEXT stage2') {
    throw FormatException('stage 2 runs after a stage 1 that ends $verdict1');
  }

  final meanA2 = _mean(a2);
  final meanB = _mean(b!);
  final rangeA2 = _range(a2);
  final rangeB = _range(b);
  final spread2 = math.max(rangeA2, rangeB);
  final d2 = meanA2 - meanB;
  final readable2 = d2.abs() > spread2;
  results.addAll({
    'mean_A2': _f(meanA2),
    'mean_B': _f(meanB),
    'range_A2': _f(rangeA2),
    'range_B': _f(rangeB),
    'spread_stage2': _f(spread2),
    'diff_A2_B': _f(d2),
    'readable_A2_B': _yesNo(readable2),
  });
  if (!readable2) return Decision(results, ['ESCALATE stage2-unreadable']);

  final r = d2 / d1;
  final left = e * (1 - r);
  results.addAll({
    'R_pct': _f(r * 100),
    'E_times_1_minus_R_pct': _f(left * 100),
  });
  if (r < 0.5) return Decision(results, ['DECISION native-core']);
  return Decision(results, [
    'DECISION burst-rendering',
    if (left >= 0.10) 'NOTE native-core-after-burst',
  ]);
}

/// Splits a stage's runs into its two variants, each with at least 2 runs and
/// as many as the other.
(List<double>, List<double>) _pair(
  List<BatteryRun> runs,
  int stage,
  String first,
  String second,
) {
  final a = <double>[];
  final b = <double>[];
  for (final run in runs) {
    if (run.variant == first) {
      a.add(run.mahPerHour);
    } else if (run.variant == second) {
      b.add(run.mahPerHour);
    } else {
      throw FormatException(
        '${run.name}: variant ${run.variant} in stage $stage '
        '(expected $first or $second)',
      );
    }
  }
  if (a.length < 2 || b.length < 2 || a.length != b.length) {
    throw FormatException(
      'stage $stage needs at least 2 runs of $first and of $second, as many '
      'of each; it has $first:${a.length},$second:${b.length}',
    );
  }
  return (a, b);
}

/// The one session all of a stage's runs share.
String _session(List<BatteryRun> runs, int stage) {
  final session = runs.first.session;
  for (final run in runs) {
    if (run.session != session) {
      throw FormatException(
        'stage $stage runs come from more than one session: '
        '${runs.first.name} in $session, ${run.name} in ${run.session}',
      );
    }
  }
  return session;
}

double _mean(List<double> values) =>
    values.reduce((x, y) => x + y) / values.length;

double _range(List<double> values) =>
    values.reduce(math.max) - values.reduce(math.min);

String _f(double value) => value.toStringAsFixed(2);

String _yesNo(bool value) => value ? 'yes' : 'no';
