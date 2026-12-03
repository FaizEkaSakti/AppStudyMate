import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as timezone_data;
import 'package:timezone/timezone.dart' as tz;

const _weekdays = {
  'Senin': DateTime.monday,
  'Selasa': DateTime.tuesday,
  'Rabu': DateTime.wednesday,
  'Kamis': DateTime.thursday,
  'Jumat': DateTime.friday,
  'Sabtu': DateTime.saturday,
  'Minggu': DateTime.sunday,
};

const _notificationChannelId = 'studymate_reminders';
const _notificationChannelName = 'Pengingat StudyMate';

final _notifications = FlutterLocalNotificationsPlugin();
Future<bool>? _initialization;
bool _initialized = false;

Future<bool> initializeLocalNotifications() {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
    return Future.value(false);
  }
  if (_initialized) return Future.value(true);
  return _initialization ??= _initializeLocalNotifications().whenComplete(() {
    if (!_initialized) _initialization = null;
  });
}

Future<bool> _initializeLocalNotifications() async {
  timezone_data.initializeTimeZones();
  final timezoneInfo = await FlutterTimezone.getLocalTimezone();
  tz.setLocalLocation(tz.getLocation(timezoneInfo.identifier));
  await _notifications.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('ic_launcher'),
    ),
  );
  _initialized = true;
  return true;
}

Future<void> requestLocalNotificationPermission() async {
  if (!await initializeLocalNotifications()) return;
  await _notifications
      .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>()
      ?.requestNotificationsPermission();
}

Future<void> syncLocalNotifications({
  required List<Map<String, dynamic>> tasks,
  required List<Map<String, dynamic>> schedules,
}) async {
  if (!await initializeLocalNotifications()) return;

  await _notifications.cancelAll();
  final now = tz.TZDateTime.now(tz.local);
  for (final schedule in schedules) {
    final id = schedule['Id']?.toString();
    final reminderAt = nextClassReminderTime(
      now: now,
      day: schedule['Day']?.toString(),
      startTime: schedule['StartTime']?.toString(),
      minutesBefore: 15,
    );
    if (id == null || id.isEmpty || reminderAt == null) continue;

    await _notifications.zonedSchedule(
      id: _notificationId('schedule:$id'),
      title: 'Pengingat jadwal kuliah',
      body: 'Kelas Anda dimulai dalam 15 menit.',
      payload: 'schedule:$id',
      scheduledDate: reminderAt,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          _notificationChannelId,
          _notificationChannelName,
          channelDescription: 'Pengingat jadwal kuliah dan deadline tugas.',
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
    );
  }

  for (final task in tasks) {
    final id = task['Id']?.toString();
    if (id == null || id.isEmpty || task['Status'] == 'DONE') continue;
    final reminderAt = taskDeadlineReminderTime(
      now: now,
      deadline: task['Deadline']?.toString(),
    );
    if (reminderAt == null) continue;

    await _notifications.zonedSchedule(
      id: _notificationId('task:$id'),
      title: 'Pengingat deadline tugas',
      body: 'Besok adalah deadline tugas Anda. Buka AppStudyMate untuk detail.',
      payload: 'task:$id',
      scheduledDate: reminderAt,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          _notificationChannelId,
          _notificationChannelName,
          channelDescription: 'Pengingat jadwal kuliah dan deadline tugas.',
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }
}

Future<void> cancelLocalNotifications() async {
  if (!await initializeLocalNotifications()) return;
  await _notifications.cancelAll();
}

tz.TZDateTime? nextClassReminderTime({
  required tz.TZDateTime now,
  required String? day,
  required String? startTime,
  required int minutesBefore,
}) {
  final weekday = _weekdays[day];
  final time = _parseTime(startTime);
  if (weekday == null || time == null || minutesBefore < 0) return null;

  final daysUntilClass =
      (weekday - now.weekday + DateTime.daysPerWeek) % DateTime.daysPerWeek;
  var classStart = tz.TZDateTime(
    now.location,
    now.year,
    now.month,
    now.day + daysUntilClass,
    time.$1,
    time.$2,
  );
  var reminderAt = classStart.subtract(Duration(minutes: minutesBefore));
  if (!reminderAt.isAfter(now)) {
    classStart = tz.TZDateTime(
      now.location,
      now.year,
      now.month,
      now.day + daysUntilClass + DateTime.daysPerWeek,
      time.$1,
      time.$2,
    );
    reminderAt = classStart.subtract(Duration(minutes: minutesBefore));
  }
  return reminderAt;
}

tz.TZDateTime? taskDeadlineReminderTime({
  required tz.TZDateTime now,
  required String? deadline,
}) {
  final parsedDeadline = DateTime.tryParse(deadline ?? '');
  if (parsedDeadline == null) return null;
  final localDeadline = tz.TZDateTime.from(parsedDeadline, now.location);
  final reminderAt = tz.TZDateTime(
    now.location,
    localDeadline.year,
    localDeadline.month,
    localDeadline.day - 1,
    18,
  );
  return reminderAt.isAfter(now) ? reminderAt : null;
}

(int, int)? _parseTime(String? value) {
  final parts = value?.split(':');
  if (parts == null || parts.length != 2) return null;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null ||
      minute == null ||
      hour < 0 ||
      hour > 23 ||
      minute < 0 ||
      minute > 59) {
    return null;
  }
  return (hour, minute);
}

int _notificationId(String value) {
  var hash = 0x811c9dc5;
  for (final codeUnit in value.codeUnits) {
    hash = ((hash ^ codeUnit) * 0x01000193) & 0x7fffffff;
  }
  return hash;
}
