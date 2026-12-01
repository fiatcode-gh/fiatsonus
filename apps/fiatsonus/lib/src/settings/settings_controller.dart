import 'package:fiatsonus_engine/fiatsonus_engine.dart';
import 'package:flutter/foundation.dart';

import '../engine/engine_log.dart';
import '../playback/playback_handler.dart';
import 'settings.dart';
import 'settings_store.dart';

/// The user's settings while the app runs: the selected soundscape and every
/// slider value. Every change goes to the [PlaybackHandler] and, once per
/// user action, to the [SettingsStore] (PLAN A7, A9).
final class SettingsController extends ChangeNotifier {
  /// [handler] must have been built with the soundscape and timer choice of
  /// [initial]. Sends every param of the selected soundscape to the engine;
  /// writes nothing.
  SettingsController({
    required this._store,
    required this.catalog,
    required this._handler,
    required Settings initial,
    this._log = logLine,
  }) : _soundscapeId = initial.soundscapeId,
       _values = {
         for (final MapEntry(:key, :value) in initial.params.entries)
           key: Map.of(value),
       } {
    assert(_handler.soundscapeId.value == initial.soundscapeId);
    assert(_handler.sleepTimer.value == initial.timer);
    _sendParams(_soundscapeId);
  }

  /// The param specs by soundscape id.
  final Map<String, List<ParamSpec>> catalog;
  final SettingsStore _store;
  final PlaybackHandler _handler;
  final void Function(String line) _log;
  String _soundscapeId;
  final Map<String, Map<String, double>> _values;
  Future<void> _writes = Future.value();

  /// The selected soundscape.
  String get soundscapeId => _soundscapeId;

  /// The params of the selected soundscape, in catalog order.
  List<ParamSpec> get params => catalog[_soundscapeId]!;

  /// The slider value of [paramId] in the selected soundscape.
  double value(String paramId) => _values[_soundscapeId]![paramId]!;

  /// Completes once every write asked for so far has finished.
  Future<void> get flushed => _writes;

  /// Selects soundscape [id]; the current id is a no-op. Sends every param
  /// of [id] to the engine before the handler switches, so a soundscape
  /// started by the switch plays at its slider values. Throws
  /// [ArgumentError] for an id outside [catalog].
  void selectSoundscape(String id) {
    if (!catalog.containsKey(id)) {
      throw ArgumentError.value(id, 'id', 'not a catalog soundscape');
    }
    if (id == _soundscapeId) return;
    _sendParams(id);
    _handler.selectSoundscape(id);
    _soundscapeId = id;
    notifyListeners();
    _persist();
  }

  /// Moves a slider: the engine hears it now; nothing is written until
  /// [commitParams].
  void setParam(String paramId, double value) {
    final clamped = clampDouble(value, 0, 1);
    _values[_soundscapeId]![paramId] = clamped;
    _handler.setParam(_soundscapeId, paramId, clamped);
    notifyListeners();
  }

  /// Writes the slider values; called when a slider change ends.
  void commitParams() => _persist();

  /// Sets every param of the selected soundscape back to its default.
  void resetParams() {
    final values = _values[_soundscapeId]!;
    for (final spec in params) {
      values[spec.id] = spec.defaultValue;
    }
    _sendParams(_soundscapeId);
    notifyListeners();
    _persist();
  }

  /// Stores the sleep-timer [choice] in the handler; throws [ArgumentError]
  /// outside `kSleepTimerChoices`.
  void setSleepTimer(Duration choice) {
    _handler.setSleepTimer(choice);
    notifyListeners();
    _persist();
  }

  /// Sends every param of soundscape [id] to the engine, in spec order.
  void _sendParams(String id) {
    final values = _values[id]!;
    for (final spec in catalog[id]!) {
      _handler.setParam(id, spec.id, values[spec.id]!);
    }
  }

  /// Queues a write of the current settings behind the earlier ones.
  void _persist() {
    final raw = encodeSettings(
      Settings(
        soundscapeId: _soundscapeId,
        params: _values,
        timer: _handler.sleepTimer.value,
      ),
      catalog,
    );
    _writes = _writes.then((_) => _write(raw));
  }

  Future<void> _write(String raw) async {
    try {
      await _store.write(raw);
      _log('FSETTINGS saved $raw');
    } catch (error) {
      _log('FSETTINGS write failed: ${error.runtimeType}');
    }
  }
}
