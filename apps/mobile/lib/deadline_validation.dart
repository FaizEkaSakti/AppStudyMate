DateTime localDateOnly(DateTime value) {
  final localValue = value.toLocal();
  return DateTime(localValue.year, localValue.month, localValue.day);
}

bool isDeadlineBeforeToday(DateTime deadline, DateTime now) =>
    localDateOnly(deadline).isBefore(localDateOnly(now));

bool isSameLocalDate(DateTime first, DateTime second) =>
    localDateOnly(first) == localDateOnly(second);
