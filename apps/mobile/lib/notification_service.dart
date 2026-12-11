import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
const _taskDeadlineRemindersEnabledKey = 'task_deadline_reminders_enabled';

final _notifications = FlutterLocalNotificationsPlugin();
Future<bool>? _initialization;
bool _initialized = false;
bool _timeZonesInitialized = false;

bool get localNotificationsSupported =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

Future<bool> areTaskDeadlineRemindersEnabled() async {
  final preferences = await SharedPreferences.getInstance();
  return preferences.getBool(_taskDeadlineRemindersEnabledKey) ?? true;
}

Future<void> setTaskDeadlineRemindersEnabled(bool enabled) async {
  final preferences = await SharedPreferences.getInstance();
  await preferences.setBool(_taskDeadlineRemindersEnabledKey, enabled);
}

Future<bool> initializeLocalNotifications() {
  if (!localNotificationsSupported) return Future.value(false);
  if (_initialized) return _refreshDeviceTimezone().then((_) => true);
  return _initialization ??= _initializeLocalNotifications().whenComplete(() {
    if (!_initialized) _initialization = null;
  });
}

Future<bool> _initializeLocalNotifications() async {
  await _refreshDeviceTimezone();
  await _notifications.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('ic_launcher'),
    ),
  );
  _initialized = true;
  return true;
}

Future<void> _refreshDeviceTimezone() async {
  if (!_timeZonesInitialized) {
    timezone_data.initializeTimeZones();
    _timeZonesInitialized = true;
  }
  final timezoneInfo = await FlutterTimezone.getLocalTimezone();
  tz.setLocalLocation(tz.getLocation(timezoneInfo.identifier));
}

Future<bool> requestLocalNotificationPermission() async {
  if (!await initializeLocalNotifications()) return false;
  final androidNotifications =
      _notifications.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
  return await androidNotifications?.requestNotificationsPermission() ?? false;
}

Future<void> syncLocalNotifications({
  required List<Map<String, dynamic>> tasks,
  required List<Map<String, dynamic>> schedules,
  bool taskDeadlineRemindersEnabled = true,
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

  if (!taskDeadlineRemindersEnabled) return;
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
  final deadlineValue = deadline?.trim();
  if (deadlineValue == null || deadlineValue.length < 10) return null;
  if (DateTime.tryParse(deadlineValue) == null) return null;
  final parsedDate = DateTime.tryParse(deadlineValue.substring(0, 10));
  if (parsedDate == null) return null;
  final reminderAt = tz.TZDateTime(
    now.location,
    parsedDate.year,
    parsedDate.month,
    parsedDate.day - 1,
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
