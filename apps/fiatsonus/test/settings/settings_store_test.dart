import 'package:fiatsonus/src/settings/settings.dart';
import 'package:fiatsonus/src/settings/settings_store.dart';
import 'package:fiatsonus_engine/fiatsonus_engine.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_settings_store.dart';

final Map<String, List<ParamSpec>> _catalog = {
  'waterfall': createSoundscape('waterfall')!.params,
  'ocean': const [ParamSpec('depth', 'Depth', 0.3)],
};

void main() {
  test('loadSettings returns the stored settings and logs them', () async {
    const stored =
        '{"v":1,"soundscape":"ocean","timerMinutes":15,'
        '"params":{"waterfall":{"height":0.1,"spray":0.2,"width":0.3,'
        '"distance":0.4},"ocean":{"depth":0.9}}}';
    final store = FakeSettingsStore()..stored = stored;
    final lines = <String>[];

    final settings = await loadSettings(store, _catalog, log: lines.add);

    expect(settings.soundscapeId, 'ocean');
    expect(settings.timer, const Duration(minutes: 15));
    expect(settings.params['ocean'], {'depth': 0.9});
    expect(lines, ['FSETTINGS loaded $stored']);
  });

  test('loadSettings logs a read error and returns defaults', () async {
    final store = FakeSettingsStore()..readError = StateError('broken');
    final lines = <String>[];

    final settings = await loadSettings(store, _catalog, log: lines.add);

    final defaults = encodeSettings(defaultSettings(_catalog), _catalog);
    expect(encodeSettings(settings, _catalog), defaults);
    expect(lines, [
      'FSETTINGS read failed: StateError',
      'FSETTINGS loaded $defaults',
    ]);
  });

  test('loadSettings with nothing stored logs the defaults', () async {
    final lines = <String>[];

    await loadSettings(FakeSettingsStore(), _catalog, log: lines.add);

    expect(lines, [
      'FSETTINGS loaded ${encodeSettings(defaultSettings(_catalog), _catalog)}',
    ]);
  });
}
