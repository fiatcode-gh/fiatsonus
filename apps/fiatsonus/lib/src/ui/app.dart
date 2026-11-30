import 'package:material_ui/material_ui.dart';

import '../playback/playback_handler.dart';
import '../settings/settings_controller.dart';
import 'app_theme.dart';
import 'main_screen.dart';

/// The app: dark only, one main screen.
final class FiatsonusApp extends StatelessWidget {
  const FiatsonusApp({
    super.key,
    required this.handler,
    required this.settings,
    required this.sampleRate,
    required this.sinkId,
  });

  final PlaybackHandler handler;
  final SettingsController settings;
  final int sampleRate;
  final String sinkId;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'fiatsonus',
    theme: buildAppTheme(),
    home: MainScreen(
      handler: handler,
      settings: settings,
      sampleRate: sampleRate,
      sinkId: sinkId,
    ),
  );
}
