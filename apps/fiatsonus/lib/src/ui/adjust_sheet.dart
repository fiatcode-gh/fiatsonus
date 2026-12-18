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
        child: TextButton(
          key: const Key('resetParams'),
          onPressed: settings.resetParams,
          child: const Text('Reset to defaults'),
        ),
      ),
      children: [
        for (final spec in settings.params)
          _ParamSlider(
            id: spec.id,
            label: spec.label,
            value: settings.value(spec.id),
            settings: settings,
          ),
      ],
    ),
  );
}

/// One param: its visible label beside a slider that plays live and is
/// written when the change ends; above the slider at large text scales.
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
    final style = Theme.of(context).textTheme.bodyMedium!;
    final fontSize = style.fontSize!;
    final scale = MediaQuery.textScalerOf(context).scale(fontSize) / fontSize;
    final text = ExcludeSemantics(child: Text(label, style: style));
    final slider = Semantics(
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
    );
    if (scale > AppSize.paramStackTextScale) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [text, slider],
      );
    }
    return Row(
      children: [
        SizedBox(width: AppSize.paramLabel, child: text),
        Expanded(child: slider),
      ],
    );
  }
}
