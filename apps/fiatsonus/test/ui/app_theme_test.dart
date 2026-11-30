import 'dart:math' as math;

import 'package:fiatsonus/src/ui/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// WCAG 2.x relative luminance of [color].
double _luminance(Color color) {
  double channel(double c) =>
      c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(color.r) +
      0.7152 * channel(color.g) +
      0.0722 * channel(color.b);
}

/// WCAG 2.x contrast ratio between [a] and [b].
double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  final theme = buildAppTheme();
  final scheme = theme.colorScheme;

  test('the scheme is dark', () {
    expect(scheme.brightness, Brightness.dark);
    expect(theme.brightness, Brightness.dark);
  });

  test('the colour pairs the screens use reach a 4.5:1 contrast', () {
    final pairs = {
      'onSurface/surface': (scheme.onSurface, scheme.surface),
      'onSurfaceVariant/surface': (scheme.onSurfaceVariant, scheme.surface),
      'onSecondaryContainer/secondaryContainer': (
        scheme.onSecondaryContainer,
        scheme.secondaryContainer,
      ),
      'onPrimary/primary': (scheme.onPrimary, scheme.primary),
      'error/surface': (scheme.error, scheme.surface),
      'primary/surface': (scheme.primary, scheme.surface),
    };
    for (final MapEntry(key: name, value: (fg, bg)) in pairs.entries) {
      expect(_contrast(fg, bg), greaterThanOrEqualTo(4.5), reason: name);
    }
  });

  test('touch targets are padded and the play button is 72 dp high', () {
    expect(theme.materialTapTargetSize, MaterialTapTargetSize.padded);
    expect(theme.sliderTheme.showValueIndicator, ShowValueIndicator.never);
    final minimum = theme.filledButtonTheme.style!.minimumSize!.resolve({});
    expect(minimum!.height, AppSize.playButton);
  });
}
