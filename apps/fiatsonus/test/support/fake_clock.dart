import 'dart:async';

import 'package:fiatsonus/src/playback/clock.dart';

/// A [Clock] for host tests: time moves only through [advance].
final class FakeClock implements Clock {
  DateTime _now = DateTime(2026, 11, 30, 23, 0);
  final List<_FakeTimer> _timers = [];

  @override
  DateTime now() => _now;

  @override
  Timer startTimer(Duration delay, void Function() onFire) {
    final timer = _FakeTimer(_now.add(delay), onFire);
    _timers.add(timer);
    return timer;
  }

  /// Timers started and neither fired nor cancelled.
  int get activeTimers => _timers.where((t) => t.isActive).length;

  /// Fires every active timer due by `now + by`, in due order with [now]
  /// at each due time, then sets [now] to `now + by`.
  void advance(Duration by) {
    final target = _now.add(by);
    while (true) {
      _timers.removeWhere((t) => !t.isActive);
      final due = _timers.where((t) => !t.due.isAfter(target)).toList()
        ..sort((a, b) => a.due.compareTo(b.due));
      if (due.isEmpty) break;
      final next = due.first;
      _now = next.due;
      next.fire();
    }
    _now = target;
  }
}

final class _FakeTimer implements Timer {
  _FakeTimer(this.due, this._onFire);

  final DateTime due;
  final void Function() _onFire;
  bool _active = true;

  void fire() {
    _active = false;
    _onFire();
  }

  @override
  bool get isActive => _active;

  @override
  int get tick => 0;

  @override
  void cancel() => _active = false;
}
