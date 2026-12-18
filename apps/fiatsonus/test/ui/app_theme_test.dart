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

  void expectContrast(Map<String, (Color, Color)> pairs, double minimum) {
    for (final MapEntry(key: name, value: (fg, bg)) in pairs.entries) {
      expect(_contrast(fg, bg), greaterThanOrEqualTo(minimum), reason: name);
    }
  }

  test('the text colour pairs reach a 4.5:1 contrast', () {
    expectContrast({
      'onSurface/surface': (scheme.onSurface, scheme.surface),
      'onSurface/surfaceContainer': (scheme.onSurface, scheme.surfaceContainer),
      'onSurface/surfaceContainerHigh': (
        scheme.onSurface,
        scheme.surfaceContainerHigh,
      ),
      'onSurface/surfaceContainerHighest': (
        scheme.onSurface,
        scheme.surfaceContainerHighest,
      ),
      'onSurfaceVariant/surface': (scheme.onSurfaceVariant, scheme.surface),
      'onSurfaceVariant/surfaceContainer': (
        scheme.onSurfaceVariant,
        scheme.surfaceContainer,
      ),
      'primary/surface': (scheme.primary, scheme.surface),
      'onPrimary/primary': (scheme.onPrimary, scheme.primary),
      'error/surface': (scheme.error, scheme.surface),
      'error/surfaceContainer': (scheme.error, scheme.surfaceContainer),
      'onSurface/surfaceContainerLow (sheet title)': (
        scheme.onSurface,
        scheme.surfaceContainerLow,
      ),
      'onSurfaceVariant/surfaceContainerLow (slider label)': (
        scheme.onSurfaceVariant,
        scheme.surfaceContainerLow,
      ),
      'primary/surfaceContainerLow (Reset)': (
        scheme.primary,
        scheme.surfaceContainerLow,
      ),
    }, 4.5);
  });

  test('the non-text colour pairs reach a 3:1 contrast', () {
    // The Play/Stop's ring, painted over its disc.
    Color ring(double alpha) => Color.alphaBlend(
      scheme.primary.withValues(alpha: alpha),
      scheme.surfaceContainer,
    );
    expectContrast({
      'primary/surface (selected marker)': (scheme.primary, scheme.surface),
      'primary/surfaceContainerHigh (selected marker on a tile)': (
        scheme.primary,
        scheme.surfaceContainerHigh,
      ),
      'outline/surface (inactive track, unselected dot)': (
        scheme.outline,
        scheme.surface,
      ),
      'outline/surfaceContainerLow (inactive track in a sheet)': (
        scheme.outline,
        scheme.surfaceContainerLow,
      ),
      'primary/surfaceContainerLow (thumb, active track in a sheet)': (
        scheme.primary,
        scheme.surfaceContainerLow,
      ),
      'onSurfaceVariant/surfaceContainerLow (drag handle)': (
        scheme.onSurfaceVariant,
        scheme.surfaceContainerLow,
      ),
      'primary/surface (selected dot)': (scheme.primary, scheme.surface),
      'primary/surfaceContainer (Play/Stop icon)': (
        scheme.primary,
        scheme.surfaceContainer,
      ),
      'onSurfaceVariant/surface (control icon)': (
        scheme.onSurfaceVariant,
        scheme.surface,
      ),
      for (final alpha in [
        AppPlay.ringIdleAlpha,
        AppPlay.ringPlayingAlpha,
      ]) ...{
        'ring $alpha/disc': (ring(alpha), scheme.surfaceContainer),
        'ring $alpha/page': (ring(alpha), scheme.surface),
      },
    }, 3.0);
  });

  test('touch targets are padded and the play button is 64 dp high', () {
    expect(theme.materialTapTargetSize, MaterialTapTargetSize.padded);
    expect(theme.sliderTheme.showValueIndicator, ShowValueIndicator.never);
    final minimum = theme.filledButtonTheme.style!.minimumSize!.resolve({});
    expect(minimum!.height, AppSize.playButton);
    expect(AppSize.playButton, 64);
  });
}
