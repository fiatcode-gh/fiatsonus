import 'package:flutter_test/flutter_test.dart';

import '../../tool/device/src/battery_decide.dart';

var _serial = 0;

/// A run of [stage] in session `s<stage>` unless [session] is given.
BatteryRun run(
  String variant,
  double mahPerHour, {
  int stage = 1,
  int minutes = 30,
  String? session,
}) => BatteryRun(
  name: 'run${++_serial}-$variant',
  stage: stage,
  session: session ?? 's$stage',
  variant: variant,
  minutes: minutes,
  mahPerHour: mahPerHour,
);

/// Stage-1 runs: [a] values of variant A, [s] values of variant S.
List<BatteryRun> stage1(List<double> a, List<double> s, {int minutes = 30}) => [
  for (final v in a) run('A', v, minutes: minutes),
  for (final v in s) run('S', v, minutes: minutes),
];

/// Stage-2 runs: [a] values of variant A, [b] values of variant B.
List<BatteryRun> stage2(List<double> a, List<double> b) => [
  for (final v in a) run('A', v, stage: 2),
  for (final v in b) run('B', v, stage: 2),
];

void main() {
  group('stage 1', () {
    test('a readable small share is no engine work', () {
      final d = decide(stage1([80.0, 80.5], [78.0, 78.5]));

      expect(d.results['readable_A1_S'], 'yes');
      expect(d.results['diff_A1_S'], '2.00');
      expect(d.results['spread_stage1'], '0.50');
      expect(d.results['E_pct'], '2.49');
      expect(d.verdict, ['DECISION no-engine-work']);
    });

    test('a readable large share calls stage 2', () {
      final d = decide(stage1([100, 100.5], [85, 85.5]));

      expect(d.verdict, ['NEXT stage2']);
    });

    test('unreadable under a 10 % spread is no engine work', () {
      final d = decide(stage1([80, 82], [79, 81]));

      expect(d.results['readable_A1_S'], 'no');
      expect(d.results['diff_A1_S'], '1.00');
      expect(d.results['spread_stage1'], '2.00');
      expect(d.verdict, ['DECISION no-engine-work']);
    });

    test('unreadable over a 10 % spread with 2 + 2 calls an extra pair', () {
      final d = decide(stage1([80, 90], [79, 88]));

      expect(d.results['readable_A1_S'], 'no');
      expect(d.results['spread_stage1'], '10.00');
      expect(d.verdict, ['NEXT extra-pair']);
    });

    test('unreadable over a 10 % spread with 3 + 3 calls one-hour runs', () {
      final d = decide(stage1([80, 90, 85], [79, 88, 84]));

      expect(d.results['runs_stage1'], 'A:3,S:3');
      expect(d.verdict, ['NEXT one-hour']);
    });

    test('unreadable over a 10 % spread at 60 minutes escalates', () {
      final d = decide(stage1([80, 90], [79, 88], minutes: 60));

      expect(d.results['minutes'], '60');
      expect(d.verdict, ['ESCALATE stage1-unreadable']);
    });

    test('a difference equal to the spread is unreadable', () {
      final d = decide(stage1([100, 102], [98, 100]));

      expect(d.results['diff_A1_S'], '2.00');
      expect(d.results['spread_stage1'], '2.00');
      expect(d.results['readable_A1_S'], 'no');
      expect(d.verdict, ['DECISION no-engine-work']);
    });

    test('E of exactly 10 % calls stage 2', () {
      final d = decide(stage1([100, 100], [90, 90]));

      expect(d.results['E_pct'], '10.00');
      expect(d.verdict, ['NEXT stage2']);
    });

    test('a spread of exactly 10 % of A1 is no engine work', () {
      final d = decide(stage1([95, 105], [95, 105]));

      expect(d.results['readable_A1_S'], 'no');
      expect(d.results['spread_stage1_pct_of_A1'], '10.00');
      expect(d.verdict, ['DECISION no-engine-work']);
    });

    test('S above A1 gives a negative share and no engine work', () {
      final d = decide(stage1([80, 80], [85, 85]));

      expect(d.results['readable_A1_S'], 'yes');
      expect(d.results['E_pct'], '-6.25');
      expect(d.verdict, ['DECISION no-engine-work']);
    });
  });

  group('stage 2', () {
    test('R of 60 % with E(1 - R) of 8 % is burst rendering alone', () {
      final d = decide([
        ...stage1([100, 100], [80, 80]),
        ...stage2([102, 102], [90, 90]),
      ]);

      expect(d.results['R_pct'], '60.00');
      expect(d.results['E_times_1_minus_R_pct'], '8.00');
      expect(d.verdict, ['DECISION burst-rendering']);
    });

    test('R of 40 % is native core', () {
      final d = decide([
        ...stage1([100, 100], [80, 80]),
        ...stage2([102, 102], [94, 94]),
      ]);

      expect(d.results['R_pct'], '40.00');
      expect(d.verdict, ['DECISION native-core']);
    });

    test('R of exactly 50 % and E(1 - R) of exactly 10 % add the note', () {
      final d = decide([
        ...stage1([100, 100], [80, 80]),
        ...stage2([100, 100], [90, 90]),
      ]);

      expect(d.results['R_pct'], '50.00');
      expect(d.results['E_times_1_minus_R_pct'], '10.00');
      expect(d.verdict, [
        'DECISION burst-rendering',
        'NOTE native-core-after-burst',
      ]);
    });

    test('a large share left after bursts adds the note', () {
      final d = decide([
        ...stage1([100, 100], [60, 60]),
        ...stage2([100, 100], [75, 75]),
      ]);

      expect(d.results['R_pct'], '62.50');
      expect(d.results['E_times_1_minus_R_pct'], '15.00');
      expect(d.verdict, [
        'DECISION burst-rendering',
        'NOTE native-core-after-burst',
      ]);
    });

    test('an unreadable stage 2 escalates without R', () {
      final d = decide([
        ...stage1([100, 100], [80, 80]),
        ...stage2([100, 100.5], [99, 101]),
      ]);

      expect(d.results['spread_stage2'], '2.00');
      expect(d.results['diff_A2_B'], '0.25');
      expect(d.results['readable_A2_B'], 'no');
      expect(d.results.containsKey('R_pct'), isFalse);
      expect(d.results.containsKey('E_times_1_minus_R_pct'), isFalse);
      expect(d.verdict, ['ESCALATE stage2-unreadable']);
    });

    test('stage 2 is judged against its own spread only', () {
      final d = decide([
        ...stage1([100, 104], [80, 80]),
        ...stage2([100, 100], [97, 97]),
      ]);

      expect(d.results['spread_stage1'], '4.00');
      expect(d.results['spread_stage2'], '0.00');
      expect(d.results['readable_A2_B'], 'yes');
      expect(d.results['R_pct'], (3 / 22 * 100).toStringAsFixed(2));
      expect(d.verdict, ['DECISION native-core']);
    });
  });

  group('invalid run sets throw', () {
    void expectInvalid(List<BatteryRun> runs) =>
        expect(() => decide(runs), throwsFormatException);

    test('variant B in stage 1', () {
      expectInvalid([
        ...stage1([100, 100], [80, 80]),
        run('B', 90),
      ]);
    });

    test('variant S in stage 2', () {
      expectInvalid([
        ...stage1([100, 100], [80, 80]),
        ...stage2([100, 100], [90, 90]),
        run('S', 90, stage: 2),
      ]);
    });

    test('a stage other than 1 or 2', () {
      expectInvalid([
        ...stage1([100, 100], [80, 80]),
        run('A', 100, stage: 3),
      ]);
    });

    test('no stage-1 runs', () {
      expectInvalid(stage2([100, 100], [90, 90]));
    });

    test('one A run in stage 1', () {
      expectInvalid(stage1([100], [80, 80]));
    });

    test('3 A runs against 2 S runs in stage 1', () {
      expectInvalid(stage1([100, 100, 100], [80, 80]));
    });

    test('one B run in stage 2', () {
      expectInvalid([
        ...stage1([100, 100], [80, 80]),
        ...stage2([100, 100], [90]),
      ]);
    });

    test('2 A runs against 3 B runs in stage 2', () {
      expectInvalid([
        ...stage1([100, 100], [80, 80]),
        ...stage2([100, 100], [90, 90, 90]),
      ]);
    });

    test('stage-1 runs from two sessions', () {
      expectInvalid([
        ...stage1([100, 100], [80]),
        run('S', 80, session: 'other'),
      ]);
    });

    test('stage 2 in the same session as stage 1', () {
      expectInvalid([
        ...stage1([100, 100], [80, 80]),
        run('A', 100, stage: 2, session: 's1'),
        run('A', 100, stage: 2, session: 's1'),
        run('B', 90, stage: 2, session: 's1'),
        run('B', 90, stage: 2, session: 's1'),
      ]);
    });

    test('mixed minutes across stages', () {
      expectInvalid([
        ...stage1([100, 100], [80, 80]),
        run('A', 100, stage: 2, minutes: 60),
        run('A', 100, stage: 2, minutes: 60),
        run('B', 90, stage: 2, minutes: 60),
        run('B', 90, stage: 2, minutes: 60),
      ]);
    });

    test('stage 2 after a stage 1 that decides no engine work', () {
      expectInvalid([
        ...stage1([80.0, 80.5], [78.0, 78.5]),
        ...stage2([100, 100], [90, 90]),
      ]);
    });
  });

  group('format', () {
    test('a stage-1 decision prints its results in order', () {
      final d = decide(stage1([80.0, 80.5], [78.0, 78.5]));

      expect(
        d.format(),
        [
          'RESULT runs_stage1=A:2,S:2',
          'RESULT minutes=30',
          'RESULT mean_A1=80.25',
          'RESULT mean_S=78.25',
          'RESULT range_A1=0.50',
          'RESULT range_S=0.50',
          'RESULT spread_stage1=0.50',
          'RESULT spread_stage1_pct_of_A1=0.62',
          'RESULT diff_A1_S=2.00',
          'RESULT readable_A1_S=yes',
          'RESULT E_pct=2.49',
          'DECISION no-engine-work',
        ].join('\n'),
      );
    });

    test('a stage-2 decision prints its results in order', () {
      final d = decide([
        ...stage1([100, 100], [60, 60]),
        ...stage2([100, 100], [75, 75]),
      ]);

      expect(
        d.format(),
        [
          'RESULT runs_stage1=A:2,S:2',
          'RESULT runs_stage2=A:2,B:2',
          'RESULT minutes=30',
          'RESULT mean_A1=100.00',
          'RESULT mean_S=60.00',
          'RESULT range_A1=0.00',
          'RESULT range_S=0.00',
          'RESULT spread_stage1=0.00',
          'RESULT spread_stage1_pct_of_A1=0.00',
          'RESULT diff_A1_S=40.00',
          'RESULT readable_A1_S=yes',
          'RESULT E_pct=40.00',
          'RESULT mean_A2=100.00',
          'RESULT mean_B=75.00',
          'RESULT range_A2=0.00',
          'RESULT range_B=0.00',
          'RESULT spread_stage2=0.00',
          'RESULT diff_A2_B=25.00',
          'RESULT readable_A2_B=yes',
          'RESULT R_pct=62.50',
          'RESULT E_times_1_minus_R_pct=15.00',
          'DECISION burst-rendering',
          'NOTE native-core-after-burst',
        ].join('\n'),
      );
    });
  });
}
