import 'package:material_ui/material_ui.dart';

/// The app's only theme: dark Material 3 from one seed colour. Colours,
/// text styles, spacing and sizes live here and nowhere else in `ui/`.
ThemeData buildAppTheme() {
  final base = ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF2F6F7E),
      brightness: Brightness.dark,
    ),
    materialTapTargetSize: MaterialTapTargetSize.padded,
  );
  return base.copyWith(
    sliderTheme: const SliderThemeData(
      showValueIndicator: ShowValueIndicator.never,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(AppSize.playButton),
        textStyle: base.textTheme.titleLarge,
      ),
    ),
  );
}

/// Spacing steps, in dp.
abstract final class AppSpace {
  static const double xs = 4;
  static const double s = 8;
  static const double m = 16;
  static const double l = 24;
  static const double xl = 32;
}

/// Component sizes, in dp.
abstract final class AppSize {
  /// The smallest touch target (Material and Android guideline).
  static const double minTouch = 48;

  /// The height of the pinned Play/Stop button.
  static const double playButton = 72;

  /// The width of a slider's label column.
  static const double paramLabel = 88;
}
