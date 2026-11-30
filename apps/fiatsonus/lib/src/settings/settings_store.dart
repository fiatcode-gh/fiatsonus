import 'package:fiatsonus_engine/fiatsonus_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../engine/engine_log.dart';
import 'settings.dart';

/// Where the encoded settings text lives.
abstract interface class SettingsStore {
  /// The stored text, or `null` when nothing was stored.
  Future<String?> read();

  /// Replaces the stored text with [raw].
  Future<void> write(String raw);
}

/// A [SettingsStore] over the platform preferences, under the key
/// `settings`.
final class PreferencesSettingsStore implements SettingsStore {
  PreferencesSettingsStore();

  static const String _key = 'settings';

  /// Created on first use: the constructor throws where no platform
  /// implementation is registered, and that error belongs to `read`/`write`.
  late final SharedPreferencesAsync _preferences = SharedPreferencesAsync();

  @override
  Future<String?> read() => _preferences.getString(_key);

  @override
  Future<void> write(String raw) => _preferences.setString(_key, raw);
}

/// Reads the settings from [store]; a read error is logged and gives the
/// defaults. Never throws.
Future<Settings> loadSettings(
  SettingsStore store,
  Map<String, List<ParamSpec>> catalog, {
  void Function(String line) log = logLine,
}) async {
  String? raw;
  try {
    raw = await store.read();
  } catch (error) {
    log('FSETTINGS read failed: ${error.runtimeType}');
  }
  final settings = decodeSettings(raw, catalog);
  log('FSETTINGS loaded ${encodeSettings(settings, catalog)}');
  return settings;
}
