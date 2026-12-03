const _weekdays = [
  'Minggu',
  'Senin',
  'Selasa',
  'Rabu',
  'Kamis',
  'Jumat',
  'Sabtu',
];

bool isScheduleVisible(Map<String, dynamic> schedule, DateTime now) {
  if (schedule['Day'] != _weekdays[now.weekday % 7]) return true;

  final timeParts = schedule['EndTime']?.toString().split(':');
  if (timeParts == null || timeParts.length != 2) return true;

  final hour = int.tryParse(timeParts[0]);
  final minute = int.tryParse(timeParts[1]);
  if (hour == null ||
      minute == null ||
      hour < 0 ||
      hour > 23 ||
      minute < 0 ||
      minute > 59) {
    return true;
  }

  final currentMinute = now.hour * 60 + now.minute;
  return currentMinute < hour * 60 + minute;
}
