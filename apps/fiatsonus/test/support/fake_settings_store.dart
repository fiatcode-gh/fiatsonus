import 'dart:async';

import 'package:fiatsonus/src/settings/settings_store.dart';

/// A [SettingsStore] for host tests: holds the stored text in memory and
/// records every write.
final class FakeSettingsStore implements SettingsStore {
  /// The text `read` returns.
  String? stored;

  /// Every text passed to `write`, in order, after it completed.
  final List<String> writes = [];

  /// When set, `read` throws it.
  Object? readError;

  /// When set, `write` throws it and records nothing.
  Object? writeError;

  /// When set, `write` waits for it before recording.
  Completer<void>? writeGate;

  @override
  Future<String?> read() async {
    if (readError case final error?) throw error;
    return stored;
  }

  @override
  Future<void> write(String raw) async {
    if (writeGate case final gate?) await gate.future;
    if (writeError case final error?) throw error;
    writes.add(raw);
    stored = raw;
  }
}
