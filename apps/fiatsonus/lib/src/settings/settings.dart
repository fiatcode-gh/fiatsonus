import 'dart:convert';

import 'package:fiatsonus_engine/fiatsonus_engine.dart';
import 'package:flutter/foundation.dart';

import '../playback/sleep_timer.dart';

/// What the app remembers between launches.
final class Settings {
  const Settings({
    required this.soundscapeId,
    required this.params,
    required this.timer,
  });

  /// The selected soundscape.
  final String soundscapeId;

  /// Slider values by soundscape id, then param id; holds every catalog
  /// soundscape and every param of it.
  final Map<String, Map<String, double>> params;

  /// The sleep-timer choice, one of [kSleepTimerChoices].
  final Duration timer;
}

/// The settings of a first launch: the first [catalog] soundscape, every
/// param at its default, timer Off.
Settings defaultSettings(Map<String, List<ParamSpec>> catalog) => Settings(
  soundscapeId: catalog.keys.first,
  params: _params(catalog, null),
  timer: Duration.zero,
);

/// Reads settings stored by [encodeSettings]. Stored text is untrusted:
/// anything unusable falls back to its default, and this never throws.
Settings decodeSettings(String? raw, Map<String, List<ParamSpec>> catalog) {
  if (raw == null) return defaultSettings(catalog);
  final Object? json;
  try {
    json = jsonDecode(raw);
  } on FormatException {
    return defaultSettings(catalog);
  }
  if (json case final Map<String, Object?> map when map['v'] == 1) {
    return Settings(
      soundscapeId: switch (map['soundscape']) {
        final String id when catalog.containsKey(id) => id,
        _ => catalog.keys.first,
      },
      params: _params(catalog, map['params']),
      timer: switch (map['timerMinutes']) {
        final int minutes => kSleepTimerChoices.firstWhere(
          (choice) => choice.inMinutes == minutes,
          orElse: () => Duration.zero,
        ),
        _ => Duration.zero,
      },
    );
  }
  return defaultSettings(catalog);
}

/// The stored text of [settings]: every [catalog] soundscape and param in
/// catalog order, so equal settings always give equal text.
String encodeSettings(
  Settings settings,
  Map<String, List<ParamSpec>> catalog,
) => jsonEncode({
  'v': 1,
  'soundscape': settings.soundscapeId,
  'timerMinutes': settings.timer.inMinutes,
  'params': {
    for (final MapEntry(key: scapeId, value: specs) in catalog.entries)
      scapeId: {
        for (final spec in specs) spec.id: settings.params[scapeId]![spec.id],
      },
  },
});

/// Every [catalog] param value read from the stored `params` value [json],
/// each falling back to its default.
Map<String, Map<String, double>> _params(
  Map<String, List<ParamSpec>> catalog,
  Object? json,
) => Map.unmodifiable({
  for (final MapEntry(key: scapeId, value: specs) in catalog.entries)
    scapeId: Map<String, double>.unmodifiable({
      for (final spec in specs)
        spec.id: _value(_entry(_entry(json, scapeId), spec.id), spec),
    }),
});

/// The value under [key] when [json] is a map, else `null`.
Object? _entry(Object? json, String key) => switch (json) {
  final Map<String, Object?> map => map[key],
  _ => null,
};

/// [json] clamped to 0..1 when it is a finite number, else the default of
/// [spec].
double _value(Object? json, ParamSpec spec) => switch (json) {
  final num value when value.isFinite => clampDouble(value.toDouble(), 0, 1),
  _ => spec.defaultValue,
};
