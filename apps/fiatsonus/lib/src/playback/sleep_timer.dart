/// The sleep-timer choices offered to the user, in display order.
/// `Duration.zero` is Off.
const List<Duration> kSleepTimerChoices = [
  Duration.zero,
  Duration(minutes: 15),
  Duration(minutes: 30),
  Duration(minutes: 45),
  Duration(minutes: 60),
  Duration(minutes: 90),
  Duration(hours: 2),
  Duration(hours: 3),
];

/// The chip text of [choice]: `Off`, `15 min` … `90 min`, `2 h`, `3 h`.
String sleepTimerLabel(Duration choice) {
  if (choice == Duration.zero) return 'Off';
  final minutes = choice.inMinutes;
  return minutes < 120 ? '$minutes min' : '${choice.inHours} h';
}

/// The spoken text of [choice]: `Off`, `15 minutes` … `2 hours`, `3 hours`.
String sleepTimerSemanticsLabel(Duration choice) {
  if (choice == Duration.zero) return 'Off';
  final minutes = choice.inMinutes;
  return minutes < 120 ? '$minutes minutes' : '${choice.inHours} hours';
}

/// [time] as `HH:mm` (24 h) or `h:mm AM|PM` (12 h); seconds are dropped.
String formatClockTime(DateTime time, {required bool use24HourFormat}) {
  final minute = time.minute.toString().padLeft(2, '0');
  if (use24HourFormat) {
    return '${time.hour.toString().padLeft(2, '0')}:$minute';
  }
  final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
  return '$hour:$minute ${time.hour < 12 ? 'AM' : 'PM'}';
}
