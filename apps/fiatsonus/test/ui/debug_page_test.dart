import 'package:fiatsonus/src/engine/engine_protocol.dart';
import 'package:fiatsonus/src/engine/engine_stats.dart';
import 'package:fiatsonus/src/ui/app_theme.dart';
import 'package:fiatsonus/src/ui/debug_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/playback_rig.dart';

Future<void> _pumpPage(WidgetTester tester, PlaybackRig rig) =>
    tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: DebugPage(
          handler: rig.handler,
          sampleRate: 48000,
          sinkId: 'soloud',
        ),
      ),
    );

String _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data!;

String _buttonLabel(WidgetTester tester) => tester
    .widget<Text>(
      find.descendant(
        of: find.byKey(const Key('playStop')),
        matching: find.byType(Text),
      ),
    )
    .data!;

void main() {
  testWidgets('play/stop follows the phase', (tester) async {
    final rig = PlaybackRig();
    await _pumpPage(tester, rig);
    expect(_buttonLabel(tester), 'Play');
    expect(_text(tester, 'phase'), 'idle');

    await tester.tap(find.byKey(const Key('playStop')));
    await tester.pump();
    expect(rig.engine.ops, ['start']);
    expect(_buttonLabel(tester), 'Stop');
    expect(_text(tester, 'phase'), 'playing');

    rig.engine.push(const EngineStateChanged(playing: true));
    await tester.pump();
    await tester.tap(find.byKey(const Key('playStop')));
    await tester.pump();
    expect(rig.engine.ops, ['start', 'stop']);
    expect(_text(tester, 'phase'), 'stopping');
    expect(_buttonLabel(tester), 'Play');

    rig.engine.push(const EngineStateChanged(playing: false));
    await tester.pump();
    expect(_text(tester, 'phase'), 'idle');
    expect(_buttonLabel(tester), 'Play');
  });

  testWidgets('a stats event updates the readout', (tester) async {
    final rig = PlaybackRig();
    await _pumpPage(tester, rig);
    expect(_text(tester, 'stats'), '—');

    rig.engine.push(
      const EngineStatsEvent(
        EngineStats(
          playMicros: 1000000,
          renderMicros: 123456,
          maxRenderMicros: 900,
          frames: 48000,
          underruns: 3,
          starvedMicros: 4500,
          overlaps: 0,
          faults: 1,
          sessions: 1,
        ),
      ),
    );
    await tester.pump();

    expect(
      _text(tester, 'stats'),
      [
        'sink: soloud',
        'rate: 48000 Hz',
        'render: 12.35 %',
        'underruns: 3',
        'starved: 4.5 ms',
        'overlaps: 0',
        'faults: 1',
        'frames: 48000',
      ].join('\n'),
    );
  });

  testWidgets('lastError is shown when set', (tester) async {
    final rig = PlaybackRig();
    await _pumpPage(tester, rig);
    expect(find.byKey(const Key('error')), findsNothing);

    rig.engine.push(const EngineError('sink failed'));
    await tester.pump();

    expect(_text(tester, 'error'), 'sink failed');
  });

  testWidgets('the timer line shows off, the idle choice and the end', (
    tester,
  ) async {
    final rig = PlaybackRig();
    await _pumpPage(tester, rig);
    expect(_text(tester, 'debugTimer'), 'timer: off');
    expect(find.text('soundscape: waterfall'), findsOneWidget);

    rig.handler.setSleepTimer(const Duration(minutes: 30));
    await tester.pump();
    expect(_text(tester, 'debugTimer'), 'timer: 30 min, idle');

    await tester.tap(find.byKey(const Key('playStop')));
    await tester.pump();
    expect(
      _text(tester, 'debugTimer'),
      'timer: 30 min, ends ${DateTime(2026, 11, 30, 23, 30).toIso8601String()}',
    );
  });

  testWidgets('the page meets the accessibility guidelines', (tester) async {
    final semantics = tester.ensureSemantics();
    final rig = PlaybackRig();
    await _pumpPage(tester, rig);
    rig.engine.push(const EngineError('sink failed'));
    await tester.pump();

    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    semantics.dispose();
  });
}
