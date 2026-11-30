import 'dart:async';

/// Wall time and timers, injected so the sleep timer is host-testable.
abstract interface class Clock {
  DateTime now();

  Timer startTimer(Duration delay, void Function() onFire);
}

/// The device clock.
final class SystemClock implements Clock {
  const SystemClock();

  @override
  DateTime now() => DateTime.now();

  @override
  Timer startTimer(Duration delay, void Function() onFire) =>
      Timer(delay, onFire);
}
