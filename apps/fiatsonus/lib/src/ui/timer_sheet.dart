import 'package:material_ui/material_ui.dart';

import '../playback/playback_handler.dart';
import '../playback/sleep_timer.dart';
import '../settings/settings_controller.dart';
import 'app_sheet.dart';
import 'app_theme.dart';
import 'choice_grid.dart';

/// Opens the sleep-timer choices in a sheet.
void showTimerSheet(
  BuildContext context, {
  required PlaybackHandler handler,
  required SettingsController settings,
}) => showAppSheet(
  context,
  builder: (_) => TimerSheet(handler: handler, settings: settings),
);

/// The sleep-timer choices; choosing one sets it and closes the sheet.
final class TimerSheet extends StatelessWidget {
  const TimerSheet({super.key, required this.handler, required this.settings});

  final PlaybackHandler handler;
  final SettingsController settings;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: handler.sleepTimer,
    builder: (context, choice, _) => AppSheetBody(
      title: 'Sleep timer',
      children: [
        ChoiceGrid(
          minCellWidth: AppSize.chipMinWidth,
          fontSize: Theme.of(context).textTheme.labelLarge!.fontSize!,
          children: [
            for (final c in kSleepTimerChoices)
              ChoiceTile(
                key: Key('timer-${c.inMinutes}'),
                identifier: 'timer-${c.inMinutes}',
                label: sleepTimerLabel(c),
                semanticsLabel: sleepTimerSemanticsLabel(c),
                selected: c == choice,
                onTap: () {
                  settings.setSleepTimer(c);
                  Navigator.of(context).pop();
                },
              ),
          ],
        ),
      ],
    ),
  );
}
