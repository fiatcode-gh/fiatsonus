import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:fiatsonus_engine/fiatsonus_engine.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'src/engine/engine_client.dart';
import 'src/playback/audio_focus.dart';
import 'src/playback/notification_permission.dart';
import 'src/playback/playback_handler.dart';
import 'src/playback/playback_notification.dart';
import 'src/settings/settings_controller.dart';
import 'src/settings/settings_store.dart';
import 'src/sink/engine_entry.dart';
import 'src/ui/app.dart';
import 'src/ui/bundled_licenses.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerBundledLicenses();
  final catalog = {
    for (final id in soundscapeIds) id: createSoundscape(id)!.params,
  };
  final store = PreferencesSettingsStore();
  final settings = await loadSettings(store, catalog);
  final engine = await IsolateEngineClient.spawn(
    sampleRate: await _outputSampleRate(),
    seed: DateTime.now().microsecondsSinceEpoch & 0x7fffffff,
    tempDirPath: (await getTemporaryDirectory()).path,
    entryPoint: engineIsolateMain,
  );
  final focus = await AudioSessionFocus.create();
  final handler = await AudioService.init(
    builder: () => PlaybackHandler(
      engine: engine,
      focus: focus,
      requestNotificationPermission: requestNotificationPermission,
      clearPlaybackNotification: clearPlaybackNotification,
      soundscapeId: settings.soundscapeId,
      sleepTimer: settings.timer,
    ),
    // androidStopForegroundOnPause: `playing` turning false is the only
    // signal audio_service has for leaving the foreground and releasing its
    // wake lock; `stop()` alone cannot, because the activity's MediaBrowser
    // keeps the service bound. PlaybackHandler keeps `playing` true through
    // a transient interruption, so the foreground service lasts until stop.
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'dev.fiatcode.fiatsonus.playback',
      androidNotificationChannelName: 'Playback',
      androidStopForegroundOnPause: true,
      androidResumeOnClick: false,
      androidNotificationIcon: 'drawable/ic_stat_fiatsonus',
    ),
  );
  final controller = SettingsController(
    store: store,
    catalog: catalog,
    handler: handler,
    initial: settings,
  );
  runApp(
    FiatsonusApp(
      handler: handler,
      settings: controller,
      sampleRate: engine.sampleRate,
      sinkId: engine.sinkId,
    ),
  );
}

/// The device's output rate when the engine supports it, else 48000
/// (PLAN 4.8).
Future<int> _outputSampleRate() async {
  try {
    final rate = await AndroidAudioManager().getOutputSampleRate();
    if (rate == 44100 || rate == 48000) return rate!;
  } on Object {
    // Fall through to the default.
  }
  return 48000;
}
