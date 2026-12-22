import 'package:material_ui/material_ui.dart';

/// The app's only theme: night and amber, set in Inter with soundscape
/// names in Instrument Serif. Colours, text styles, spacing and sizes live
/// here and nowhere else in `ui/`.
ThemeData buildAppTheme() {
  const scheme = ColorScheme(
    brightness: Brightness.dark,
    primary: Color(0xFFF2B36B),
    onPrimary: Color(0xFF14161C),
    primaryContainer: Color(0xFF3A2D1C),
    onPrimaryContainer: Color(0xFFFAD9B0),
    secondary: Color(0xFFA7ABB6),
    onSecondary: Color(0xFF14161C),
    secondaryContainer: Color(0xFF2B2F3B),
    onSecondaryContainer: Color(0xFFF6F3EE),
    tertiary: Color(0xFFA7ABB6),
    onTertiary: Color(0xFF14161C),
    tertiaryContainer: Color(0xFF2B2F3B),
    onTertiaryContainer: Color(0xFFF6F3EE),
    error: Color(0xFFFFB4A9),
    onError: Color(0xFF14161C),
    errorContainer: Color(0xFF5C1A14),
    onErrorContainer: Color(0xFFFFDAD5),
    surface: Color(0xFF14161C),
    surfaceDim: Color(0xFF14161C),
    surfaceBright: Color(0xFF33374A),
    surfaceContainerLowest: Color(0xFF0F1115),
    surfaceContainerLow: Color(0xFF181A21),
    surfaceContainer: Color(0xFF1C1F27),
    surfaceContainerHigh: Color(0xFF232631),
    surfaceContainerHighest: Color(0xFF2B2F3B),
    onSurface: Color(0xFFF6F3EE),
    onSurfaceVariant: Color(0xFFA7ABB6),
    outline: Color(0xFF6B7080),
    outlineVariant: Color(0xFF2E323D),
    shadow: Color(0xFF000000),
    scrim: Color(0xFF000000),
    inverseSurface: Color(0xFFF6F3EE),
    onInverseSurface: Color(0xFF14161C),
    inversePrimary: Color(0xFF8A5A1E),
    surfaceTint: Color(0x00000000),
  );
  final base = ThemeData(
    colorScheme: scheme,
    fontFamily: 'Inter',
    materialTapTargetSize: MaterialTapTargetSize.padded,
    splashFactory: InkRipple.splashFactory,
    scaffoldBackgroundColor: scheme.surface,
  );
  final type = base.textTheme;
  final textTheme = type.copyWith(
    displayLarge: type.displayLarge!.copyWith(
      fontFamily: 'Instrument Serif',
      fontSize: 72,
      fontWeight: FontWeight.w400,
      height: 1.15,
      letterSpacing: -0.5,
    ),
    headlineMedium: type.headlineMedium!.copyWith(
      fontFamily: 'Instrument Serif',
      fontSize: 32,
      fontWeight: FontWeight.w400,
      height: 1.2,
      letterSpacing: 0,
    ),
    titleLarge: type.titleLarge!.copyWith(
      fontSize: 20,
      fontWeight: FontWeight.w600,
      height: 28 / 20,
      letterSpacing: -0.2,
    ),
    titleMedium: type.titleMedium!.copyWith(
      fontSize: 17,
      fontWeight: FontWeight.w600,
      height: 24 / 17,
      letterSpacing: 0,
    ),
    titleSmall: type.titleSmall!.copyWith(
      fontSize: 15,
      fontWeight: FontWeight.w500,
      height: 20 / 15,
      letterSpacing: 0,
    ),
    labelLarge: type.labelLarge!.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w500,
      height: 20 / 14,
      letterSpacing: 0.1,
    ),
    labelMedium: type.labelMedium!.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      height: 16 / 12,
      letterSpacing: 0.6,
    ),
    labelSmall: type.labelSmall!.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      height: 16 / 12,
      letterSpacing: 2.0,
    ),
    bodyLarge: type.bodyLarge!.copyWith(
      fontSize: 16,
      fontWeight: FontWeight.w400,
      height: 1.5,
      letterSpacing: 0,
    ),
    bodyMedium: type.bodyMedium!.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w400,
      height: 20 / 14,
      letterSpacing: 0,
    ),
  );
  return base.copyWith(
    textTheme: textTheme,
    appBarTheme: AppBarThemeData(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleSpacing: AppSpace.l,
      toolbarHeight: AppSize.appBar,
      titleTextStyle: textTheme.titleLarge,
    ),
    sliderTheme: SliderThemeData(
      showValueIndicator: ShowValueIndicator.never,
      trackHeight: 4,
      activeTrackColor: scheme.primary,
      thumbColor: scheme.primary,
      inactiveTrackColor: scheme.outline,
      overlayColor: scheme.primary.withValues(alpha: 0.12),
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
      overlayShape: const RoundSliderOverlayShape(
        overlayRadius: AppSize.sliderOverlay,
      ),
      trackShape: const RoundedRectSliderTrackShape(),
      tickMarkShape: SliderTickMarkShape.noTickMark,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(AppSize.playButton),
        shape: const StadiumBorder(),
        textStyle: textTheme.titleMedium,
        iconSize: 24,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(textStyle: textTheme.labelLarge),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: scheme.surfaceContainerHighest,
      contentTextStyle: textTheme.bodyMedium!.copyWith(color: scheme.onSurface),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      modalBackgroundColor: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      modalElevation: 0,
      showDragHandle: true,
      dragHandleColor: scheme.onSurfaceVariant,
      dragHandleSize: const Size(32, 4),
      modalBarrierColor: scheme.scrim.withValues(alpha: 0.6),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppSize.sheetRadius),
        ),
      ),
    ),
  );
}

/// Spacing steps, in dp.
abstract final class AppSpace {
  static const double xs = 4;
  static const double s = 8;
  static const double sm = 12;
  static const double m = 16;
  static const double l = 24;
  static const double xl = 32;
}

/// Component sizes, in dp.
abstract final class AppSize {
  /// The height of an app bar.
  static const double appBar = 56;

  /// The height of the debug page's stadium Play/Stop button.
  static const double playButton = 64;

  /// The diameter of the main screen's round Play/Stop and its icon size.
  static const double playRound = 88;
  static const double playIcon = 40;

  /// The width of the round Play/Stop's ring.
  static const double playRing = 1.5;

  /// The minimum height of the About page's coffee button.
  static const double coffeeButton = 56;

  /// A page dot's tap target, its diameter and the selected dot's width.
  static const double dotTarget = 48;
  static const double dot = 8;
  static const double dotSelectedWidth = 24;

  /// The hero's gaps: eyebrow to hero, name to description, hero to dots.
  static const double heroTopGap = 12;
  static const double heroNameGap = 8;
  static const double heroDotsGap = 8;

  /// The minimum height of a sheet's title row (a tap target's height).
  static const double sheetTitleHeight = 48;

  /// A slider's overlay radius: half its 48 dp touch height, and how far its
  /// track's ends sit inside it, so a label inset by it lines up with the
  /// track.
  static const double sliderOverlay = 24;

  /// The icon size of the adjust sheet's Reset.
  static const double resetIcon = 18;

  /// The header lockup's ink box (the 1× PNG's size).
  static const double lockupWidth = 175;
  static const double lockupHeight = 18;

  /// The minimum height of a timer choice.
  static const double chipHeight = 48;

  /// The narrowest a timer choice gets at 1.0× text.
  static const double chipMinWidth = 80;

  /// The corner radius of a choice.
  static const double tileRadius = 12;

  /// The width of the selected choice's border.
  static const double selectedBorder = 1.5;

  /// The diameter of the selected choice's seed dot.
  static const double seedDot = 6;

  /// The top corner radius of a bottom sheet.
  static const double sheetRadius = 28;

  /// The minimum height of a main-screen control.
  static const double controlHeight = 48;

  /// The icon size of a main-screen control.
  static const double controlIcon = 20;

  /// The corner radius of a control's pressed and focus highlight.
  static const double controlRadius = 12;

  /// The most lines the status error takes before it ellipsizes.
  static const int statusErrorLines = 3;

  /// The height of the hero's seed wave.
  static const double waveHeight = 112;
}

/// The seed wave's look and its response to the output level: one smoothed
/// loudness sets both how far its swells rise and how fast they flow outward.
abstract final class AppWave {
  /// The wave's colour alpha while idle (full colour while playing).
  static const double idleAlpha = 0.4;

  /// The output level, in dBFS, at and below which the wave is flattest.
  static const double quietDbfs = -36.0;

  /// The output level, in dBFS, at and above which the wave swells fully.
  static const double loudDbfs = -16.0;

  /// The swell scale, as a fraction of the full construction, at [quietDbfs].
  static const double quietScale = 0.15;

  /// The swell scale of the rest (idle) shape.
  static const double restScale = 0.7;

  /// The flow speed, in half-waves per second, at [quietDbfs].
  static const double quietSpeed = 0.15;

  /// The flow speed, in half-waves per second, at [loudDbfs].
  static const double loudSpeed = 1.2;

  /// The time constant of the loudness that sets the swell and the flow
  /// speed.
  static const Duration smoothing = Duration(milliseconds: 1200);
}

/// The main screen's round Play/Stop: a dark disc whose amber ring is a
/// little brighter while playing.
abstract final class AppPlay {
  /// The ring's alpha over the disc while idle or stopping.
  static const double ringIdleAlpha = 0.6;

  /// The ring's alpha while playing or interrupted.
  static const double ringPlayingAlpha = 0.9;
}

/// Text style pieces shared beyond the theme's roles.
abstract final class AppText {
  /// Equal-width digits, so counters do not jitter as they change.
  static const List<FontFeature> tabularFigures = [
    FontFeature.tabularFigures(),
  ];
}

/// Motion durations, and the switch that turns them off.
abstract final class AppMotion {
  /// The seed wave's blend between its idle and playing looks.
  static const Duration settle = Duration(milliseconds: 600);

  /// The hero's page change on a dot tap or another programmatic change.
  static const Duration page = Duration(milliseconds: 350);

  /// The curve of [page].
  static const Curve emphasized = Curves.easeInOutCubic;

  /// A small state change: the selected soundscape dot's width and colour.
  static const Duration short = Duration(milliseconds: 150);

  /// A control's state change: the Play/Stop button's colours and icon.
  static const Duration medium = Duration(milliseconds: 250);

  /// The curve of [short] and [medium].
  static const Curve standard = Curves.easeOutCubic;

  /// [duration], or zero when the platform asks for reduced motion.
  static Duration of(BuildContext context, Duration duration) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
}
