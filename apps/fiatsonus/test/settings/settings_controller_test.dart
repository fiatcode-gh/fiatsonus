import 'dart:async';
import 'dart:convert';

import 'package:fiatsonus/src/engine/device_sink.dart';
import 'package:fiatsonus/src/settings/settings.dart';
import 'package:fiatsonus/src/settings/settings_controller.dart';
import 'package:fiatsonus/src/settings/settings_store.dart';
import 'package:fiatsonus_engine/fiatsonus_engine.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_settings_store.dart';
import '../support/playback_rig.dart';

final Map<String, List<ParamSpec>> _catalog = {
  'waterfall': createSoundscape('waterfall')!.params,
  'ocean': const [ParamSpec('depth', 'Depth', 0.3)],
};

List<ParamSpec> get _waterfall => _catalog['waterfall']!;

const String _stored =
    '{"v":1,"soundscape":"waterfall","timerMinutes":0,'
    '"params":{"waterfall":{"height":0.8}}}';

/// A controller over a [PlaybackRig] and a [FakeSettingsStore], built from
/// [stored] like the app does at launch.
final class _Setup {
  _Setup({String stored = _stored}) {
    final initial = decodeSettings(stored, _catalog);
    rig = PlaybackRig(
      soundscapeId: initial.soundscapeId,
      sleepTimer: initial.timer,
    );
    controller = SettingsController(
      store: store,
      catalog: _catalog,
      handler: rig.handler,
      initial: initial,
      log: log.add,
    )..addListener(() => notifications++);
  }

  late final PlaybackRig rig;
  final FakeSettingsStore store = FakeSettingsStore();
  final List<String> log = [];
  late final SettingsController controller;
  int notifications = 0;

  /// Forgets what construction sent to the engine.
  _Setup cleared() {
    rig.engine.params.clear();
    return this;
  }
}

Map<String, Object?> _decoded(String raw) =>
    jsonDecode(raw) as Map<String, Object?>;

void main() {
  test('construction sends the stored values to the engine in spec order '
      'without writing or playing', () async {
    final setup = _Setup();
    await setup.controller.flushed;

    expect(setup.rig.engine.params, [
      for (final spec in _waterfall)
        ('waterfall', spec.id, spec.id == 'height' ? 0.8 : spec.defaultValue),
    ]);
    expect(setup.controller.soundscapeId, 'waterfall');
    expect(setup.controller.params, _waterfall);
    expect(setup.controller.value('height'), 0.8);
    expect(setup.store.writes, isEmpty);
    expect(setup.rig.engine.calls, isEmpty);
  });

  test(
    'a drag sends every value to the engine and writes only on commit',
    () async {
      final setup = _Setup().cleared();

      for (var i = 1; i <= 20; i++) {
        setup.controller.setParam('spray', i / 20);
      }
      await setup.controller.flushed;

      expect(setup.rig.engine.params, hasLength(20));
      expect(setup.rig.engine.params.last, ('waterfall', 'spray', 1.0));
      expect(setup.store.writes, isEmpty);

      setup.controller.commitParams();
      await setup.controller.flushed;

      expect(setup.store.writes, hasLength(1));
      final raw = setup.store.writes.single;
      expect(decodeSettings(raw, _catalog).params['waterfall']!['spray'], 1.0);
      expect(setup.log, ['FSETTINGS saved $raw']);
    },
  );

  test('setParam clamps to 0..1', () {
    final setup = _Setup().cleared();

    setup.controller.setParam('height', -1);
    expect(setup.controller.value('height'), 0);
    setup.controller.setParam('height', 2);
    expect(setup.controller.value('height'), 1);

    expect(setup.rig.engine.params, [
      ('waterfall', 'height', 0.0),
      ('waterfall', 'height', 1.0),
    ]);
  });

  group('resetParams', () {
    test('sets every param back to its default with one write', () async {
      final setup = _Setup().cleared();
      setup.controller.setParam('spray', 0.9);
      setup.rig.engine.params.clear();

      setup.controller.resetParams();
      await setup.controller.flushed;

      for (final spec in _waterfall) {
        expect(setup.controller.value(spec.id), spec.defaultValue);
      }
      expect(setup.rig.engine.params, [
        for (final spec in _waterfall)
          ('waterfall', spec.id, spec.defaultValue),
      ]);
      expect(setup.store.writes, hasLength(1));
      expect(
        decodeSettings(setup.store.writes.single, _catalog).params['waterfall'],
        {for (final spec in _waterfall) spec.id: spec.defaultValue},
      );
    });

    test('reaches the engine while playing', () async {
      final setup = _Setup();
      await setup.rig.playing();
      setup.rig.engine.params.clear();

      setup.controller.resetParams();

      expect(setup.rig.engine.params, [
        for (final spec in _waterfall)
          ('waterfall', spec.id, spec.defaultValue),
      ]);
    });
  });

  group('selectSoundscape', () {
    test('while idle switches, sends its params and writes', () async {
      final setup = _Setup().cleared();

      setup.controller.selectSoundscape('ocean');
      await setup.controller.flushed;

      expect(setup.controller.soundscapeId, 'ocean');
      expect(setup.controller.params, _catalog['ocean']);
      expect(setup.rig.engine.params, [('ocean', 'depth', 0.3)]);
      expect(setup.store.writes, hasLength(1));
      expect(setup.store.writes.single, contains('"soundscape":"ocean"'));

      await setup.rig.handler.play();
      expect(setup.rig.engine.calls.single.soundscapeId, 'ocean');
    });

    test('while playing sends the new params before starting it, writes '
        'and notifies once', () async {
      final setup = _Setup();
      await setup.rig.playing();
      setup.rig.engine.sent.clear();

      setup.controller.selectSoundscape('ocean');
      await setup.controller.flushed;

      final sent = setup.rig.engine.sent;
      final start = sent.indexOf('start ocean 1000');
      expect(start, isNot(-1), reason: '$sent');
      for (final spec in _catalog['ocean']!) {
        final param = sent.indexOf(
          'param ocean ${spec.id} ${spec.defaultValue}',
        );
        expect(param, inInclusiveRange(0, start - 1), reason: spec.id);
      }
      expect(setup.rig.handler.soundscapeId.value, 'ocean');
      expect(setup.store.writes, hasLength(1));
      expect(setup.store.writes.single, contains('"soundscape":"ocean"'));
      expect(setup.notifications, 1);
    });

    test('while stopping stores the choice and sends its params without '
        'starting it', () async {
      final setup = _Setup();
      await setup.rig.playing();
      await setup.rig.handler.stop();
      setup.rig.engine.sent.clear();

      setup.controller.selectSoundscape('ocean');
      await setup.controller.flushed;

      expect(setup.controller.soundscapeId, 'ocean');
      expect(setup.rig.handler.soundscapeId.value, 'ocean');
      expect(setup.rig.engine.sent, ['param ocean depth 0.3']);
      expect(setup.store.writes, hasLength(1));
      expect(setup.store.writes.single, contains('"soundscape":"ocean"'));
    });

    test('slider values are kept per soundscape across a switch while '
        'playing', () async {
      final setup = _Setup();
      await setup.rig.playing();
      setup.controller.setParam('spray', 0.9);

      setup.controller.selectSoundscape('ocean');
      setup.rig.engine.params.clear();
      setup.controller.selectSoundscape('waterfall');

      expect(setup.controller.value('spray'), 0.9);
      expect(setup.controller.value('height'), 0.8);
      expect(setup.rig.engine.params, contains(('waterfall', 'spray', 0.9)));
      expect(setup.rig.engine.calls.last, (
        op: 'start',
        soundscapeId: 'waterfall',
        fade: kSwitchInFade,
      ));
    });

    test('an unknown id throws', () {
      final setup = _Setup();

      expect(
        () => setup.controller.selectSoundscape('city'),
        throwsArgumentError,
      );
      expect(setup.rig.handler.soundscapeId.value, 'waterfall');
    });

    test('the selected id changes nothing', () async {
      final setup = _Setup().cleared();

      setup.controller.selectSoundscape('waterfall');
      await setup.controller.flushed;

      expect(setup.store.writes, isEmpty);
      expect(setup.rig.engine.params, isEmpty);
      expect(setup.notifications, 0);
    });
  });

  group('setSleepTimer', () {
    test('stores the choice in the handler and writes', () async {
      final setup = _Setup();

      setup.controller.setSleepTimer(const Duration(minutes: 30));
      await setup.controller.flushed;

      expect(setup.rig.handler.sleepTimer.value, const Duration(minutes: 30));
      expect(setup.store.writes, hasLength(1));
      expect(setup.store.writes.single, contains('"timerMinutes":30'));
    });

    test('an invalid choice throws without writing', () async {
      final setup = _Setup();

      expect(
        () => setup.controller.setSleepTimer(const Duration(minutes: 7)),
        throwsArgumentError,
      );
      await setup.controller.flushed;

      expect(setup.store.writes, isEmpty);
      expect(setup.notifications, 0);
    });
  });

  test('writes run one at a time in action order', () async {
    final setup = _Setup();
    final gate = setup.store.writeGate = Completer<void>();
    var flushed = false;

    setup.controller.setSleepTimer(const Duration(minutes: 15));
    setup.controller.selectSoundscape('ocean');
    setup.controller.setSleepTimer(const Duration(minutes: 45));
    unawaited(setup.controller.flushed.then((_) => flushed = true));
    await pumpEventQueue();

    expect(setup.store.writes, isEmpty);
    expect(flushed, isFalse);

    gate.complete();
    await pumpEventQueue();

    expect(
      [
        for (final raw in setup.store.writes)
          (_decoded(raw)['timerMinutes'], _decoded(raw)['soundscape']),
      ],
      [(15, 'waterfall'), (15, 'ocean'), (45, 'ocean')],
    );
    expect(flushed, isTrue);
  });

  test('a failed write is logged and the next one still happens', () async {
    final setup = _Setup();
    setup.store.writeError = StateError('disk full');

    setup.controller.setSleepTimer(const Duration(minutes: 15));
    await setup.controller.flushed;

    expect(setup.log, ['FSETTINGS write failed: StateError']);
    expect(setup.store.writes, isEmpty);

    setup.store.writeError = null;
    setup.controller.setSleepTimer(const Duration(minutes: 30));
    await setup.controller.flushed;

    expect(setup.store.writes, hasLength(1));
    expect(setup.log.last, 'FSETTINGS saved ${setup.store.writes.single}');
  });

  test('what the controller saves loads back the same', () async {
    final setup = _Setup();

    setup.controller
      ..setParam('width', 0.15)
      ..commitParams()
      ..selectSoundscape('ocean')
      ..setParam('depth', 0.65)
      ..commitParams()
      ..setSleepTimer(const Duration(hours: 2));
    await setup.controller.flushed;

    final loaded = await loadSettings(setup.store, _catalog, log: (_) {});
    expect(loaded.soundscapeId, 'ocean');
    expect(loaded.timer, const Duration(hours: 2));
    expect(loaded.params['ocean'], {'depth': 0.65});
    expect(loaded.params['waterfall'], {
      for (final spec in _waterfall)
        spec.id: switch (spec.id) {
          'height' => 0.8,
          'width' => 0.15,
          _ => spec.defaultValue,
        },
    });
  });

  test('listeners hear once per action', () {
    final setup = _Setup();

    setup.controller.setParam('height', 0.2);
    expect(setup.notifications, 1);
    setup.controller.commitParams();
    expect(setup.notifications, 1);
    setup.controller.resetParams();
    expect(setup.notifications, 2);
    setup.controller.selectSoundscape('ocean');
    expect(setup.notifications, 3);
    setup.controller.setSleepTimer(const Duration(minutes: 60));
    expect(setup.notifications, 4);
  });
}
