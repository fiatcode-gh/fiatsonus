import 'package:material_ui/material_ui.dart';

import '../playback/soundscape_names.dart';
import '../settings/settings_controller.dart';
import 'app_sheet.dart';
import 'app_theme.dart';

/// Opens the selected soundscape's sliders and Reset in a sheet.
void showAdjustSheet(
  BuildContext context, {
  required SettingsController settings,
}) => showAppSheet(context, builder: (_) => AdjustSheet(settings: settings));

/// The selected soundscape's name over its sliders, with Reset beside it.
final class AdjustSheet extends StatelessWidget {
  const AdjustSheet({super.key, required this.settings});

  final SettingsController settings;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: settings,
    builder: (context, _) => AppSheetBody(
      title: soundscapeName(settings.soundscapeId),
      titleStyle: Theme.of(context).textTheme.headlineMedium,
      action: Semantics(
        container: true,
        identifier: 'resetParams',
        child: TextButton.icon(
          key: const Key('resetParams'),
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
            iconSize: AppSize.resetIcon,
          ),
          onPressed: settings.resetParams,
          icon: const Icon(Icons.restart_alt),
          label: const Text('Reset to defaults'),
        ),
      ),
      children: [
        for (final (i, spec) in settings.params.indexed) ...[
          if (i > 0) const SizedBox(height: AppSpace.sm),
          _ParamSlider(
            id: spec.id,
            label: spec.label,
            value: settings.value(spec.id),
            settings: settings,
          ),
        ],
      ],
    ),
  );
}

/// One param: its visible label above a full-width slider that plays live
/// and is written when the change ends; the label lines up with the track.
final class _ParamSlider extends StatelessWidget {
  const _ParamSlider({
    required this.id,
    required this.label,
    required this.value,
    required this.settings,
  });

  final String id;
  final String label;
  final double value;
  final SettingsController settings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSize.sliderOverlay,
          ),
          child: ExcludeSemantics(
            child: Text(
              label,
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
        Semantics(
          container: true,
          identifier: 'param-$id',
          child: Slider(
            key: Key('param-$id'),
            value: value,
            label: label,
            semanticFormatterCallback: (v) => '${(v * 100).round()} %',
            onChanged: (v) => settings.setParam(id, v),
            onChangeEnd: (_) => settings.commitParams(),
          ),
        ),
      ],
    );
  }
}
